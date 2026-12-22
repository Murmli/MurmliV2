using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Subscriptions;

public sealed partial class SubscriptionRefresher
{
    private readonly MurmliDbContext context;

    private readonly RevenueCatClient client;

    private readonly CreditLedger ledger;

    private readonly BillingSettingsReader settingsReader;

    private readonly TimeProvider timeProvider;

    private readonly ILogger<SubscriptionRefresher> logger;

    internal SubscriptionRefresher(
        MurmliDbContext context,
        RevenueCatClient client,
        CreditLedger ledger,
        BillingSettingsReader settingsReader,
        TimeProvider timeProvider,
        ILogger<SubscriptionRefresher> logger
    )
    {
        this.context = context;
        this.client = client;
        this.ledger = ledger;
        this.settingsReader = settingsReader;
        this.timeProvider = timeProvider;
        this.logger = logger;
    }

    // Throws RevenueCatUnavailableException and then keeps the stored state
    public async Task<SubscriptionRefreshResult> RefreshAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        if (!await context.Users.AnyAsync(user => user.Id == accountId && user.DeletionStartedAt == null, cancellationToken))
        {
            return SubscriptionRefreshResult.AccountGone;
        }

        // Taken before the query, so the answer of a slower older query never replaces a newer one
        var fetchedAt = timeProvider.GetUtcNow();
        var reported = await client.GetSubscriptionsAsync(accountId, cancellationToken);
        var renewalTolerance = await settingsReader.GetAsync(BillingSettings.RenewalTolerance, cancellationToken);
        var hasChanged = false;
        if (
            !await ledger.ExecuteAsync(
                accountId,
                // A replay after an ambiguous commit finds the state stored, but this call has changed it
                async (balance, attemptCancellationToken) =>
                    hasChanged |= await StoreAsync(balance, reported, fetchedAt, renewalTolerance, attemptCancellationToken),
                cancellationToken
            )
        )
        {
            return SubscriptionRefreshResult.AccountGone;
        }

        return hasChanged ? SubscriptionRefreshResult.Changed : SubscriptionRefreshResult.Unchanged;
    }

    // State and bookings in one transaction: a refund that was stored but not booked would never come to light again
    private async Task<bool> StoreAsync(
        LockedCreditBalance balance,
        IReadOnlyList<RevenueCatSubscription> reported,
        DateTimeOffset fetchedAt,
        TimeSpan renewalTolerance,
        CancellationToken cancellationToken
    )
    {
        var subscriptions = await context
            .Set<Subscription>()
            .Where(subscription => subscription.AccountId == balance.AccountId)
            .AsTracking()
            .ToListAsync(cancellationToken);
        if (subscriptions.Any(subscription => subscription.FetchedAt > fetchedAt))
        {
            // An instance whose clock runs ahead stored it, so this answer can be the newer one
            if (subscriptions.Any(subscription => subscription.FetchedAt > timeProvider.GetUtcNow()))
            {
                throw new RevenueCatUnavailableException(retryAfter: null);
            }

            return false;
        }

        // Two customers found by the search can list the same subscription
        var reportedById = reported.DistinctBy(subscription => subscription.Id).ToDictionary(subscription => subscription.Id);
        foreach (
            var added in reportedById.Values.ExceptBy(subscriptions.Select(subscription => subscription.Id), subscription => subscription.Id).ToList()
        )
        {
            var subscription = new Subscription
            {
                AccountId = balance.AccountId,
                Id = added.Id,
                Environment = added.Environment,
            };
            context.Set<Subscription>().Add(subscription);
            subscriptions.Add(subscription);
        }

        var refundedSubscriptions = subscriptions
            .Where(subscription => subscription.Apply(reportedById.GetValueOrDefault(subscription.Id), balance.Now, renewalTolerance))
            .ToList();
        var hasChanged = context.ChangeTracker.Entries<Subscription>().Any(entry => entry.State != EntityState.Unchanged);
        foreach (var subscription in subscriptions)
        {
            subscription.FetchedAt = fetchedAt;
        }

        // Refunds first: both steps can change the lock, so their order matters
        foreach (var subscription in refundedSubscriptions)
        {
            await balance.ExpireRefundedAsync(subscription.Id, subscription.RefundedPeriodStartsAt!.Value, cancellationToken);
        }

        foreach (var subscription in subscriptions.Where(subscription => subscription.HasRunningPaidPeriod(balance.Now)))
        {
            balance.ExpireStartingCredits();
            balance.LiftRefundLock();
            await GrantQuotaAsync(balance, subscription, cancellationToken);
        }

        return hasChanged;
    }

    private async Task GrantQuotaAsync(LockedCreditBalance balance, Subscription subscription, CancellationToken cancellationToken)
    {
        var setting = BillingSettings.SubscriptionQuota(subscription.ProductId);
        if (await settingsReader.FindAsync(setting, cancellationToken) is not { } quota)
        {
            await LogSubscriptionQuotaMissingOutsideRequestAsync(setting.Name);
            return;
        }

        if (
            !await balance.TryGrantQuotaAsync(
                subscription.Id,
                subscription.PaidPeriodStartsAt!.Value,
                subscription.PaidPeriodEndsAt!.Value,
                quota,
                cancellationToken
            )
        )
        {
            LogQuotaGrantedToOtherAccount(balance.AccountId);
        }
    }

    // The log scope and the trace of a request would put the account next to the product
    private Task LogSubscriptionQuotaMissingOutsideRequestAsync(string settingName)
    {
        using (ExecutionContext.SuppressFlow())
        {
            return Task.Run(() => LogSubscriptionQuotaMissing(settingName));
        }
    }
}
