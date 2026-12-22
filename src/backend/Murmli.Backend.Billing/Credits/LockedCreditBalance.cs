using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Credits;

// Valid only inside the callback of CreditLedger.ExecuteAsync, whose transaction holds the lock
public sealed class LockedCreditBalance
{
    private readonly CreditLedger ledger;

    private readonly MurmliDbContext context;

    private readonly CreditBalance balance;

    private readonly List<CreditLot> lots;

    internal LockedCreditBalance(CreditLedger ledger, MurmliDbContext context, CreditBalance balance, DateTimeOffset now, List<CreditLot> lots)
    {
        this.ledger = ledger;
        this.context = context;
        this.balance = balance;
        this.lots = lots;
        Now = now;
    }

    public Guid AccountId => balance.AccountId;

    public DateTimeOffset Now { get; }

    public void ExpireStartingCredits() =>
        Expire("starting-credits-expiry", CreditExpiryCause.Subscription, lot => lot.Kind == CreditBookingKind.StartingCredits);

    // Can also lock the account, the rules are in https://github.com/Murmli/BackOffice/issues/23
    public async Task ExpireRefundedAsync(string subscriptionId, DateTimeOffset periodStartsAt, CancellationToken cancellationToken = default)
    {
        var isConsumed = await IsConsumedAsync(subscriptionId, cancellationToken);
        balance.IsRefundLocked |= isConsumed;
        Expire(
            $"store-refund:{subscriptionId}:{periodStartsAt.ToUnixTimeMilliseconds()}",
            CreditExpiryCause.StoreRefund,
            lot => isConsumed || lot.SubscriptionId == subscriptionId
        );
    }

    public void LiftRefundLock() => balance.IsRefundLocked = false;

    // False if another account got the quota of this period
    public async Task<bool> TryGrantQuotaAsync(
        string subscriptionId,
        DateTimeOffset periodStartsAt,
        DateTimeOffset periodEndsAt,
        int amount,
        CancellationToken cancellationToken = default
    )
    {
        var grantedLot = await context
            .Set<CreditLot>()
            .AsTracking()
            .SingleOrDefaultAsync(lot => lot.SubscriptionId == subscriptionId && lot.PeriodStartsAt == periodStartsAt, cancellationToken);
        if (grantedLot is null)
        {
            ledger.AddGrant(
                CreateOperation($"quota:{subscriptionId}:{periodStartsAt.ToUnixTimeMilliseconds()}"),
                new CreditLot
                {
                    Id = Guid.NewGuid(),
                    AccountId = AccountId,
                    Kind = CreditBookingKind.Quota,
                    Amount = amount,
                    SubscriptionId = subscriptionId,
                    PeriodStartsAt = periodStartsAt,
                    ExpiresAt = periodEndsAt,
                    CreatedAt = Now,
                }
            );
            return true;
        }

        if (grantedLot.AccountId != AccountId)
        {
            return false;
        }

        // A store can move the end of a paid period, which never brings back a lot that is already expired
        grantedLot.ExpiresAt = periodEndsAt;
        return true;
    }

    private async Task<bool> IsConsumedAsync(string subscriptionId, CancellationToken cancellationToken) =>
        await context
            .Set<CreditBookingLot>()
            .Where(change =>
                context.Set<CreditLot>().Any(lot => lot.Id == change.LotId && lot.AccountId == AccountId && lot.SubscriptionId == subscriptionId)
                // Only debits and reversals name an action; the kinds themselves would show up as literals in the recorded statement
                && context.Set<CreditBooking>().Any(booking => booking.Id == change.BookingId && booking.ActionKind != null)
            )
            .SumAsync(change => (long)change.Amount, cancellationToken) < 0;

    private void Expire(string operationId, CreditExpiryCause cause, Func<CreditLot, bool> isAffected)
    {
        var affectedLots = lots.Where(lot => lot.ExpiredAt is null && isAffected(lot)).ToList();
        if (affectedLots.Count > 0)
        {
            ledger.AddExpiry(CreateOperation(operationId), cause, affectedLots);
        }
    }

    private CreditOperation CreateOperation(string operationId) => new(AccountId, operationId, Guid.NewGuid(), Now);
}
