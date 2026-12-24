using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Subscriptions;

public sealed class SubscriptionReader
{
    private readonly MurmliDbContext context;

    private readonly BillingSettingsReader settingsReader;

    private readonly TimeProvider timeProvider;

    internal SubscriptionReader(MurmliDbContext context, BillingSettingsReader settingsReader, TimeProvider timeProvider)
    {
        this.context = context;
        this.settingsReader = settingsReader;
        this.timeProvider = timeProvider;
    }

    public async Task<bool> HasActiveSubscriptionAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var endedBefore = timeProvider.GetUtcNow() - await settingsReader.GetAsync(BillingSettings.RenewalTolerance, cancellationToken);
        return await context
            .Set<Subscription>()
            .AnyAsync(subscription => subscription.AccountId == accountId && subscription.ActiveUntil > endedBefore, cancellationToken);
    }
}
