using System.Data;
using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Configuration;
using Murmli.Backend.Billing.Diagnostics;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Credits;

public sealed class CreditLedger
{
    private readonly MurmliDbContext context;

    private readonly BillingTelemetry telemetry;

    private readonly TimeProvider timeProvider;

    private readonly string lockTimeout;

    internal CreditLedger(MurmliDbContext context, BillingTelemetry telemetry, TimeProvider timeProvider, IOptions<BillingOptions> options)
    {
        this.context = context;
        this.telemetry = telemetry;
        this.timeProvider = timeProvider;
        lockTimeout = string.Create(CultureInfo.InvariantCulture, $"{(long)options.Value.LockTimeout.TotalMilliseconds}ms");
    }

    // The caller saves together with the new account and calls RecordCommittedBookings afterwards
    public void AddStartingCredits(Guid accountId, int amount, DateTimeOffset now)
    {
        context.Set<CreditBalance>().Add(new CreditBalance { AccountId = accountId });
        if (amount > 0)
        {
            var bookedAt = now.TruncateToMilliseconds();
            AddGrant(
                new CreditOperation(accountId, "starting-credits", Guid.NewGuid(), bookedAt),
                new CreditLot
                {
                    Id = Guid.NewGuid(),
                    AccountId = accountId,
                    Kind = CreditBookingKind.StartingCredits,
                    Amount = amount,
                    CreatedAt = bookedAt,
                }
            );
        }
    }

    public void RecordCommittedBookings()
    {
        foreach (var entry in context.ChangeTracker.Entries<CreditBooking>())
        {
            telemetry.RecordBooking(entry.Entity);
        }
    }

    public async Task<IReadOnlyList<CreditLot>> GetOpenLotsAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNow().TruncateToMilliseconds();
        var lots = await OpenLotsOf(accountId).AsNoTracking().ToListAsync(cancellationToken);
        if (lots.Any(lot => lot.IsDue(now) && lot.Remaining != 0))
        {
            lots = await ExecuteUnitAsync(
                async attemptCancellationToken =>
                {
                    List<CreditLot> openLots = [];
                    if (await LockBalanceAsync(accountId, attemptCancellationToken) is { } balance)
                    {
                        await ChangeBalanceAsync(
                            balance,
                            now,
                            remainingLots =>
                            {
                                openLots = remainingLots;
                                return Task.CompletedTask;
                            },
                            attemptCancellationToken
                        );
                    }

                    return openLots;
                },
                cancellationToken
            );
        }

        return [.. InOrderOfUse(lots.Where(lot => !lot.IsDue(now)))];
    }

    public async Task<Guid> GetPayerAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        await context
            .GetCreditPayers()
            .Where(payer => payer.AccountId == accountId)
            .Select(payer => (Guid?)payer.PayerAccountId)
            .SingleOrDefaultAsync(cancellationToken)
        ?? accountId;

    // Of the balance that pays for the account, with debits and reversals only for its own orders
    public async Task<IReadOnlyList<CreditBookingEntry>> GetBookingsAsync(
        Guid accountId,
        CreditBookingPosition? before,
        int count,
        CancellationToken cancellationToken = default
    )
    {
        var payerAccountId = await GetPayerAsync(accountId, cancellationToken);
        // Books the due expiries, which belong to the history from their date on
        await GetOpenLotsAsync(payerAccountId, cancellationToken);
        // The history shows changes of the balance, and an expiry can leave it as it is
        var bookings = context
            .Set<CreditBooking>()
            .Where(booking =>
                booking.AccountId == payerAccountId
                && booking.Amount != 0
                && (booking.ActionKind == null || booking.OrderingAccountId == accountId)
            );
        return await TakePage(bookings, before, count)
            // As stored: a kind that only a newer version knows must not fail the whole page
            .Select(booking => new CreditBookingEntry(
                booking.Id,
                (string)(object)booking.Kind,
                (string?)(object?)booking.Cause,
                (string?)(object?)booking.ActionKind,
                booking.Amount,
                booking.BookedAt
            ))
            .ToListAsync(cancellationToken);
    }

    // Of the own balance, also of a member of a shared subscription, with the orders of everyone it pays for. For the admin area only: the app
    // shows neither the orders of others nor the reason and the author of a correction
    public async Task<IReadOnlyList<OwnCreditBookingEntry>> GetOwnBookingsAsync(
        Guid accountId,
        CreditBookingPosition? before,
        int count,
        CancellationToken cancellationToken = default
    )
    {
        // Books the due expiries, as for the app
        await GetOpenLotsAsync(accountId, cancellationToken);
        var bookings = context.Set<CreditBooking>().Where(booking => booking.AccountId == accountId && booking.Amount != 0);
        return await TakePage(bookings, before, count)
            .LeftJoin(
                context.Set<CreditCorrection>(),
                booking => booking.Id,
                correction => correction.BookingId,
                (booking, correction) => new { Booking = booking, Correction = correction }
            )
            .LeftJoin(
                context.Users,
                entry => entry.Correction!.AuthorAccountId,
                author => author.Id,
                (entry, author) =>
                    new OwnCreditBookingEntry(
                        new CreditBookingEntry(
                            entry.Booking.Id,
                            (string)(object)entry.Booking.Kind,
                            (string?)(object?)entry.Booking.Cause,
                            (string?)(object?)entry.Booking.ActionKind,
                            entry.Booking.Amount,
                            entry.Booking.BookedAt
                        ),
                        // An order without an account is one of a deleted member
                        entry.Booking.ActionKind != null && entry.Booking.OrderingAccountId != accountId,
                        entry.Correction == null ? null : entry.Correction.Reason,
                        author == null ? null : author.DisplayName
                    )
            )
            .ToListAsync(cancellationToken);
    }

    // The callback may run again. It writes through the same context without saving, so its changes and the bookings commit together.
    // False if the account is gone or its deletion has begun
    public Task<bool> ExecuteAsync(
        Guid accountId,
        Func<LockedCreditBalance, CancellationToken, Task> executeAsync,
        CancellationToken cancellationToken = default
    ) =>
        ExecuteUnitAsync(
            async attemptCancellationToken =>
            {
                if (
                    // Before the balance, like an account deletion
                    !await context.LockActiveAccountForShareAsync(accountId, attemptCancellationToken)
                    || await LockOrCreateBalanceAsync(accountId, attemptCancellationToken) is not { } balance
                )
                {
                    return false;
                }

                var now = timeProvider.GetUtcNow().TruncateToMilliseconds();
                await ChangeBalanceAsync(
                    balance,
                    now,
                    lots => executeAsync(new LockedCreditBalance(this, context, balance, now, lots), attemptCancellationToken),
                    attemptCancellationToken
                );
                return true;
            },
            cancellationToken
        );

    // For a lookup only: the unit that debits checks the cover again under its lock
    public IQueryable<Guid> GetCoveredAccountIds() =>
        GetUnexpiredLots().GroupBy(lot => lot.AccountId).Where(lots => lots.Sum(lot => (long)lot.Remaining) > 0).Select(lots => lots.Key);

    // To show only: neither locks nor books what is due. An account that is gone is missing
    public Task<List<CreditBalanceState>> GetBalancesAsync(IReadOnlyCollection<Guid> accountIds, CancellationToken cancellationToken = default)
    {
        var lots = GetUnexpiredLots();
        var payers = context.GetCreditPayers();
        return context
            .Users.Where(user => accountIds.Contains(user.Id))
            .Select(user => new CreditBalanceState(
                user.Id,
                lots.Where(lot => lot.AccountId == user.Id).Sum(lot => (long)lot.Remaining),
                payers.Any(payer => payer.AccountId == user.Id && payer.PayerAccountId != user.Id),
                context.Set<CreditBalance>().Any(balance => balance.AccountId == user.Id && balance.IsRefundLocked)
            ))
            .ToListAsync(cancellationToken);
    }

    // Always the own balance, also of a member of a shared subscription
    public async Task<CreditCorrectionResult> CorrectAsync(
        Guid accountId,
        Guid operationId,
        int amount,
        string reason,
        Guid authorAccountId,
        CancellationToken cancellationToken = default
    )
    {
        if (amount == 0)
        {
            throw new ArgumentOutOfRangeException(nameof(amount), "The amount must not be zero.");
        }

        var result = CreditCorrectionResult.AccountGone;
        var isExecuted = await ExecuteAsync(
            accountId,
            async (balance, attemptCancellationToken) =>
                result = await balance.CorrectAsync(operationId, amount, reason, authorAccountId, attemptCancellationToken),
            cancellationToken
        );
        // A repeated attempt may find the account gone after an earlier one had set a result
        return isExecuted ? result : CreditCorrectionResult.AccountGone;
    }

    // Newest first, for the admin area only: the app shows neither the reason nor who corrected
    public Task<List<CreditCorrectionEntry>> GetCorrectionsAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        context
            .Set<CreditBooking>()
            .Where(booking => booking.AccountId == accountId)
            .Join(
                context.Set<CreditCorrection>(),
                booking => booking.Id,
                correction => correction.BookingId,
                (booking, correction) =>
                    new
                    {
                        booking.Id,
                        booking.Amount,
                        booking.BookedAt,
                        correction.Reason,
                        correction.AuthorAccountId,
                    }
            )
            .OrderByDescending(correction => correction.BookedAt)
            .ThenByDescending(correction => correction.Id)
            .LeftJoin(
                context.Users,
                correction => correction.AuthorAccountId,
                user => user.Id,
                (correction, user) =>
                    new CreditCorrectionEntry(correction.Amount, correction.Reason, correction.BookedAt, user == null ? null : user.DisplayName)
            )
            .ToListAsync(cancellationToken);

    // By lots, not by the time of the bookings: a reversal can still give credits back to an earlier period
    public Task<List<CreditUsage>> GetUsageOfRunningPeriodAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNow();
        return context
            .Set<CreditLot>()
            .Where(lot => lot.AccountId == accountId && lot.SubscriptionId != null && lot.ExpiredAt == null && lot.ExpiresAt > now)
            .Join(context.Set<CreditBookingLot>(), lot => lot.Id, change => change.LotId, (_, change) => change)
            .Join(
                context.Set<CreditBooking>().Where(booking => booking.ActionKind != null),
                change => change.BookingId,
                booking => booking.Id,
                (change, booking) => new { booking.OrderingAccountId, change.Amount }
            )
            .GroupBy(change => change.OrderingAccountId)
            .Select(changes => new CreditUsage(changes.Key, -changes.Sum(change => (long)change.Amount)))
            .ToListAsync(cancellationToken);
    }

    // Decides who pays: the payer of the shared subscription the account belongs to, otherwise the account itself.
    // The start runs in the transaction of the debit, so neither exists without the other
    public Task<CreditDebitResult> DebitAsync(
        Guid orderingAccountId,
        Guid orderId,
        CreditActionKind actionKind,
        int amount,
        Func<CancellationToken, Task<bool>> tryStartAsync,
        CancellationToken cancellationToken = default
    )
    {
        ThrowIfNotPositive(amount);
        return ExecuteUnitAsync(
            async attemptCancellationToken =>
            {
                // Without a row nothing is locked, so a later read could see the lot of a concurrent first grant
                if (await LockPayingBalanceAsync(orderingAccountId, attemptCancellationToken) is not { } balance)
                {
                    return CreditDebitResult.NotCovered;
                }

                // On all balances: the payer may have changed before a repetition
                if (await context.Set<CreditBooking>().AnyAsync(booking => booking.Id == orderId, attemptCancellationToken))
                {
                    return CreditDebitResult.AlreadyBooked;
                }

                var operation = CreateOperation(balance.AccountId, orderId.ToString()) with { BookingId = orderId };
                var result = CreditDebitResult.NotCovered;
                await ChangeBalanceAsync(
                    balance,
                    operation.BookedAt,
                    async lots =>
                    {
                        if (lots.GetTotal() <= 0)
                        {
                            return;
                        }

                        result = CreditDebitResult.NotStarted;
                        if (await tryStartAsync(attemptCancellationToken))
                        {
                            AddDebit(operation, actionKind, orderingAccountId, lots, amount);
                            result = CreditDebitResult.Booked;
                        }
                    },
                    attemptCancellationToken
                );
                return result;
            },
            cancellationToken
        );
    }

    public async Task<CreditBookingResult> ReverseAsync(Guid orderId, CancellationToken cancellationToken = default)
    {
        // Safe without the lock: a debit only ever loses the account that ordered and only goes with the one that paid
        var debit = await context.Set<CreditBooking>().AsNoTracking().SingleOrDefaultAsync(booking => booking.Id == orderId, cancellationToken);
        if (debit is null)
        {
            return CreditBookingResult.AccountGone;
        }

        var operation = CreateOperation(debit.AccountId, $"reversal:{orderId}");
        return await ExecuteUnitAsync(
            async attemptCancellationToken =>
            {
                if (await LockBalanceAsync(operation.AccountId, attemptCancellationToken) is not { } balance)
                {
                    return CreditBookingResult.AccountGone;
                }

                if (await IsBookedAsync(operation, attemptCancellationToken))
                {
                    return CreditBookingResult.AlreadyBooked;
                }

                await ChangeBalanceAsync(
                    balance,
                    operation.BookedAt,
                    _ => AddReversalAsync(operation, debit, attemptCancellationToken),
                    attemptCancellationToken
                );
                return CreditBookingResult.Booked;
            },
            cancellationToken
        );
    }

    public Task<List<AccountAccessChange>> GetAccessChangesAsync(CancellationToken cancellationToken = default) =>
        context
            .Set<CreditBalance>()
            .Where(balance => balance.AccessChangeId != null)
            .Select(balance => new AccountAccessChange(balance.AccountId, balance.AccessChangeId!.Value))
            .ToListAsync(cancellationToken);

    // A unit that has committed since the change was read has replaced its id, so its own change stays open
    public Task CompleteAccessChangeAsync(AccountAccessChange change, CancellationToken cancellationToken = default) =>
        context
            .Set<CreditBalance>()
            .Where(balance => balance.AccountId == change.AccountId && balance.AccessChangeId == change.ChangeId)
            .ExecuteUpdateAsync(setters => setters.SetProperty(balance => balance.AccessChangeId, (Guid?)null), cancellationToken);

    // For changes outside the ledger, in the transaction of the caller. An account from before the credits has no balance yet
    public Task MarkAccessChangedAsync(Guid[] accountIds, CancellationToken cancellationToken = default) =>
        context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO billing.balances (account_id, access_change_id)
            SELECT id, gen_random_uuid() FROM identity.users
            WHERE id = ANY ({accountIds}) AND deletion_started_at IS NULL
            ORDER BY id
            ON CONFLICT (account_id) DO UPDATE SET access_change_id = excluded.access_change_id
            """,
            cancellationToken
        );

    // In the transaction of the caller, as its last lock. The caller calls RecordCommittedBookings after the commit
    public async Task ExpireStartingCreditsInCurrentTransactionAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        if (await LockBalanceAsync(accountId, cancellationToken) is not { } balance)
        {
            return;
        }

        var now = timeProvider.GetUtcNow().TruncateToMilliseconds();
        await ChangeBalanceAsync(
            balance,
            now,
            lots =>
            {
                new LockedCreditBalance(this, context, balance, now, lots).ExpireStartingCredits();
                return Task.CompletedTask;
            },
            cancellationToken
        );
    }

    private async Task<TResult> ExecuteUnitAsync<TResult>(
        Func<CancellationToken, Task<TResult>> executeAttemptAsync,
        CancellationToken cancellationToken
    )
    {
        try
        {
            var result = await context
                .Database.CreateExecutionStrategy()
                .ExecuteInTransactionAsync(
                    async attemptCancellationToken =>
                    {
                        context.ChangeTracker.Clear();
                        context.Database.AutoSavepointsEnabled = false;
                        await context.Database.ExecuteSqlAsync(
                            $"SELECT set_config('lock_timeout', {lockTimeout}, true)",
                            attemptCancellationToken
                        );
                        return await executeAttemptAsync(attemptCancellationToken);
                    },
                    // A replay after an ambiguous commit finds the operation booked and the lots expired and changes nothing
                    _ => Task.FromResult(false),
                    IsolationLevel.ReadCommitted,
                    cancellationToken
                );
            RecordCommittedBookings();
            return result;
        }
        finally
        {
            // The caller goes on with this context: its next save must not write what a failed unit left behind
            context.ChangeTracker.Clear();
        }
    }

    // A LINQ operator after FromSql would wrap the lock in a subquery
    private async Task<CreditBalance?> LockBalanceAsync(Guid accountId, CancellationToken cancellationToken) =>
        (
            await context
                .Set<CreditBalance>()
                .FromSql($"SELECT * FROM billing.balances WHERE account_id = {accountId} FOR NO KEY UPDATE")
                .AsTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();

    // First the membership: its end waits until the order has started, so nobody pays for an account that has left.
    // Null also if the account got a payer while this waited for its own balance, the last lock of an approval
    private async Task<CreditBalance?> LockPayingBalanceAsync(Guid orderingAccountId, CancellationToken cancellationToken)
    {
        var payerAccountIds = await context
            .Database.SqlQuery<Guid>(
                $"""
                SELECT shared.payer_account_id AS "Value"
                FROM billing.shared_subscription_members AS member
                JOIN billing.shared_subscriptions AS shared ON shared.id = member.shared_subscription_id
                WHERE member.account_id = {orderingAccountId}
                FOR KEY SHARE OF member
                """
            )
            .ToListAsync(cancellationToken);
        if (payerAccountIds is [var payerAccountId])
        {
            return await LockBalanceAsync(payerAccountId, cancellationToken);
        }

        var balance = await LockBalanceAsync(orderingAccountId, cancellationToken);
        return await context.GetCreditPayers().AnyAsync(payer => payer.AccountId == orderingAccountId, cancellationToken) ? null : balance;
    }

    private async Task<CreditBalance?> LockOrCreateBalanceAsync(Guid accountId, CancellationToken cancellationToken)
    {
        if (await LockBalanceAsync(accountId, cancellationToken) is { } balance)
        {
            return balance;
        }

        await context.Database.ExecuteSqlAsync(
            $"INSERT INTO billing.balances (account_id) VALUES ({accountId}) ON CONFLICT (account_id) DO NOTHING",
            cancellationToken
        );
        // A concurrent unit may have inserted the row, then only this lock protects it
        return await LockBalanceAsync(accountId, cancellationToken);
    }

    internal Task<bool> IsBookedAsync(CreditOperation operation, CancellationToken cancellationToken) =>
        context
            .Set<CreditBooking>()
            .AnyAsync(booking => booking.AccountId == operation.AccountId && booking.OperationId == operation.Id, cancellationToken);

    private IQueryable<CreditLot> GetUnexpiredLots()
    {
        var now = timeProvider.GetUtcNow();
        return context.Set<CreditLot>().Where(lot => lot.ExpiredAt == null && (lot.ExpiresAt == null || lot.ExpiresAt > now));
    }

    private IQueryable<CreditLot> OpenLotsOf(Guid accountId) =>
        context.Set<CreditLot>().Where(lot => lot.AccountId == accountId && lot.ExpiredAt == null);

    // Every unit saves here, so no booking and no new state of a subscription can miss that the account may now do more or less
    private async Task ChangeBalanceAsync(
        CreditBalance balance,
        DateTimeOffset now,
        Func<List<CreditLot>, Task> changeAsync,
        CancellationToken cancellationToken
    )
    {
        var openLots = await OpenLotsOf(balance.AccountId).AsTracking().ToListAsync(cancellationToken);
        var wasCovered = openLots.GetTotal() > 0;
        balance.DepletedAt = openLots.FindDepletion(now) ?? balance.DepletedAt;
        var lots = ExpireDueLots(balance.AccountId, openLots, now);
        var isCoveredBeforeChange = lots.GetTotal() > 0;
        await changeAsync(lots);

        var isCovered =
            context
                .ChangeTracker.Entries<CreditLot>()
                .Select(entry => entry.Entity)
                .Where(lot => lot.AccountId == balance.AccountId && lot.ExpiredAt is null)
                .GetTotal() > 0;
        if (isCoveredBeforeChange && !isCovered)
        {
            balance.DepletedAt = now;
        }

        if (
            wasCovered != isCoveredBeforeChange
            || isCoveredBeforeChange != isCovered
            || context.Entry(balance).Property(entry => entry.IsRefundLocked).IsModified
            // Even without a change: the subscription may have ended by time since the last answer of RevenueCat
            || context.ChangeTracker.Entries<Subscription>().Any()
        )
        {
            balance.AccessChangeId = Guid.NewGuid();
        }

        await context.SaveChangesAsync(cancellationToken);
    }

    private List<CreditLot> ExpireDueLots(Guid accountId, List<CreditLot> lots, DateTimeOffset now)
    {
        foreach (var lot in lots.Where(lot => lot.IsDue(now)))
        {
            if (lot.Remaining == 0)
            {
                lot.ExpiredAt = lot.ExpiresAt;
            }
            else
            {
                AddExpiry(
                    new CreditOperation(accountId, $"expiry:{lot.Id}", Guid.NewGuid(), lot.ExpiresAt!.Value),
                    CreditExpiryCause.Date,
                    [lot]
                );
            }
        }

        return [.. lots.Where(lot => lot.ExpiredAt is null)];
    }

    internal void AddGrant(CreditOperation operation, CreditLot lot)
    {
        context.Set<CreditLot>().Add(lot);
        AddBooking(operation, lot.Kind, lot.Amount);
        ChangeRemaining(operation, lot, lot.Amount);
    }

    private void AddDebit(CreditOperation operation, CreditActionKind actionKind, Guid orderingAccountId, List<CreditLot> lots, int amount)
    {
        AddBooking(operation, CreditBookingKind.Debit, -amount, actionKind: actionKind, orderingAccountId: orderingAccountId);
        TakeFromLots(operation, lots, amount);
    }

    // Only what the lots cover, so none falls below zero
    internal void AddDeduction(CreditOperation operation, List<CreditLot> lots, int amount)
    {
        AddBooking(operation, CreditBookingKind.Correction, -amount);
        TakeFromLots(operation, lots, amount);
    }

    private void TakeFromLots(CreditOperation operation, List<CreditLot> lots, int amount)
    {
        var sources = InOrderOfUse(lots.Where(lot => lot.Remaining > 0)).ToList();
        var outstanding = amount;
        foreach (var lot in sources)
        {
            // The last lot also carries what no lot covers
            var taken = lot == sources[^1] ? outstanding : Math.Min(outstanding, lot.Remaining);
            ChangeRemaining(operation, lot, -taken);
            outstanding -= taken;
            if (outstanding == 0)
            {
                break;
            }
        }
    }

    private async Task AddReversalAsync(CreditOperation operation, CreditBooking debit, CancellationToken cancellationToken)
    {
        AddBooking(
            operation,
            CreditBookingKind.Reversal,
            -debit.Amount,
            actionKind: debit.ActionKind,
            orderingAccountId: await LockNamedAccountAsync(debit.OrderingAccountId, cancellationToken)
        );
        var changes = await context
            .Set<CreditBookingLot>()
            .Where(change => change.BookingId == debit.Id)
            .Join(context.Set<CreditLot>(), change => change.LotId, lot => lot.Id, (change, lot) => new { change.Amount, Lot = lot })
            .AsTracking()
            .ToListAsync(cancellationToken);
        foreach (var change in changes)
        {
            ChangeRemaining(operation, change.Lot, -change.Amount);
            if (change.Lot.ExpiredAt is not { } expiredAt)
            {
                continue;
            }

            // An expiry by date has no booking if nothing was left, and none in the database yet if this unit books it
            var cause = await context
                .Set<CreditBooking>()
                .Where(booking => booking.AccountId == operation.AccountId && booking.BookedAt == expiredAt && booking.Cause != null)
                .Select(booking => booking.Cause)
                .FirstOrDefaultAsync(cancellationToken);
            AddExpiry(
                new CreditOperation(operation.AccountId, $"expiry:{change.Lot.Id}:{debit.Id}", Guid.NewGuid(), operation.BookedAt),
                cause ?? CreditExpiryCause.Date,
                [change.Lot]
            );
        }
    }

    // Null if it was deleted in the meantime: what this unit writes must not name it any more
    internal async Task<Guid?> LockNamedAccountAsync(Guid? accountId, CancellationToken cancellationToken) =>
        await context
            .Database.SqlQuery<Guid>($"SELECT account_id AS \"Value\" FROM billing.balances WHERE account_id = {accountId} FOR KEY SHARE")
            .ToListAsync(cancellationToken)
            is [var lockedAccountId]
            ? lockedAccountId
            : null;

    internal void AddExpiry(CreditOperation operation, CreditExpiryCause cause, List<CreditLot> lots)
    {
        AddBooking(operation, CreditBookingKind.Expiry, -lots.Sum(lot => lot.Remaining), cause);
        foreach (var lot in lots)
        {
            lot.ExpiredAt ??= operation.BookedAt;
            if (lot.Remaining != 0)
            {
                ChangeRemaining(operation, lot, -lot.Remaining);
            }
        }
    }

    private void AddBooking(
        CreditOperation operation,
        CreditBookingKind kind,
        int amount,
        CreditExpiryCause? cause = null,
        CreditActionKind? actionKind = null,
        Guid? orderingAccountId = null
    ) =>
        context
            .Set<CreditBooking>()
            .Add(
                new CreditBooking
                {
                    Id = operation.BookingId,
                    AccountId = operation.AccountId,
                    OperationId = operation.Id,
                    Kind = kind,
                    Cause = cause,
                    ActionKind = actionKind,
                    OrderingAccountId = orderingAccountId,
                    Amount = amount,
                    BookedAt = operation.BookedAt,
                }
            );

    private void ChangeRemaining(CreditOperation operation, CreditLot lot, int change)
    {
        lot.Remaining += change;
        context
            .Set<CreditBookingLot>()
            .Add(
                new CreditBookingLot
                {
                    BookingId = operation.BookingId,
                    LotId = lot.Id,
                    Amount = change,
                }
            );
    }

    private CreditOperation CreateOperation(Guid accountId, string operationId) =>
        new(accountId, operationId, Guid.NewGuid(), timeProvider.GetUtcNow().TruncateToMilliseconds());

    private static IQueryable<CreditBooking> TakePage(IQueryable<CreditBooking> bookings, CreditBookingPosition? before, int count)
    {
        if (before is not null)
        {
            bookings = bookings.Where(booking =>
                EF.Functions.LessThan(ValueTuple.Create(booking.BookedAt, booking.Id), ValueTuple.Create(before.BookedAt, before.Id))
            );
        }

        return bookings.OrderByDescending(booking => booking.BookedAt).ThenByDescending(booking => booking.Id).Take(count);
    }

    private static IEnumerable<CreditLot> InOrderOfUse(IEnumerable<CreditLot> lots) =>
        lots.OrderBy(lot => lot.ExpiresAt is null).ThenBy(lot => lot.ExpiresAt).ThenBy(lot => lot.CreatedAt).ThenBy(lot => lot.Id);

    private static void ThrowIfNotPositive(int amount)
    {
        if (amount <= 0)
        {
            // Without the actual value, which no message may contain
            throw new ArgumentOutOfRangeException(nameof(amount), "The amount must be greater than zero.");
        }
    }
}
