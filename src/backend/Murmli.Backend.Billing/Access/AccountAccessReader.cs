using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Access;

public sealed class AccountAccessReader(MurmliDbContext context, BillingSettingsReader settingsReader, TimeProvider timeProvider)
{
    // Counts what has expired by now without booking it, so it neither locks nor writes
    public async Task<AccountAccess> ReadAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var renewalTolerance = await settingsReader.GetAsync(BillingSettings.RenewalTolerance, cancellationToken);
        var depletionTolerance = await settingsReader.GetAsync(BillingSettings.DepletionTolerance, cancellationToken);
        var payers = context.GetCreditPayers().Where(payer => payer.AccountId == accountId).Select(payer => (Guid?)payer.PayerAccountId);
        var account = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => new
            {
                user.IsAiLocked,
                user.IsLocked,
                IsRefundLocked = context
                    .Set<CreditBalance>()
                    .Where(balance => balance.AccountId == accountId)
                    .Select(balance => (bool?)balance.IsRefundLocked)
                    .SingleOrDefault(),
                DepletedAt = context
                    .Set<CreditBalance>()
                    .Where(paying => paying.AccountId == (payers.SingleOrDefault() ?? accountId))
                    .Select(paying => paying.DepletedAt)
                    .SingleOrDefault(),
                ActiveUntil = context
                    .Set<Subscription>()
                    .Where(subscription => subscription.AccountId == accountId)
                    .Max(subscription => subscription.ActiveUntil),
                // An OR over both accounts would read the subscriptions of all accounts
                SharedActiveUntil = context
                    .Set<Subscription>()
                    .Where(subscription => subscription.AccountId == payers.SingleOrDefault())
                    .Max(subscription => subscription.ActiveUntil),
                OpenLots = context
                    .Set<CreditLot>()
                    .Where(lot => lot.AccountId == (payers.SingleOrDefault() ?? accountId) && lot.ExpiredAt == null && lot.Remaining != 0)
                    .ToList(),
            })
            .AsNoTracking()
            .SingleOrDefaultAsync(cancellationToken);
        var access = new AccountAccess(
            AccountAccessReason.None,
            account?.IsRefundLocked is true,
            account?.IsAiLocked is true,
            account?.IsLocked is true
        );
        // Null for an account without a balance
        if (account?.IsRefundLocked is not false)
        {
            return access;
        }

        var now = timeProvider.GetUtcNow();
        var endedBefore = now - renewalTolerance;
        if (account.ActiveUntil > endedBefore || account.SharedActiveUntil > endedBefore)
        {
            return access with { Reason = AccountAccessReason.Subscription };
        }

        var isCovered =
            account.OpenLots.Where(lot => !lot.IsDue(now)).GetTotal() > 0
            // An instance whose clock is ahead may have stored the depletion, which must not look like a delay where none is set
            || (depletionTolerance > TimeSpan.Zero && (account.OpenLots.FindDepletion(now) ?? account.DepletedAt) > now - depletionTolerance);
        return isCovered ? access with { Reason = AccountAccessReason.Credits } : access;
    }

    public Task<bool> IsLockedAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        context.Users.AnyAsync(user => user.Id == accountId && user.IsLocked, cancellationToken);

    // Only of the account itself, not what another account shares with it
    public async Task<IReadOnlyList<AccountSubscription>> GetSubscriptionsAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var endedBefore = timeProvider.GetUtcNow() - await settingsReader.GetAsync(BillingSettings.RenewalTolerance, cancellationToken);
        var subscriptions = await context
            .Set<Subscription>()
            .AsNoTracking()
            .Where(subscription => subscription.AccountId == accountId)
            .OrderByDescending(subscription => subscription.PeriodStartsAt)
            .ThenBy(subscription => subscription.Id)
            .ToListAsync(cancellationToken);
        return [.. subscriptions.Select(subscription => new AccountSubscription(subscription, subscription.ActiveUntil > endedBefore))];
    }

    public async Task<bool> HasShareableSubscriptionAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var endedBefore = timeProvider.GetUtcNow() - await settingsReader.GetAsync(BillingSettings.RenewalTolerance, cancellationToken);
        var productIds = await context
            .Set<Subscription>()
            .Where(subscription => subscription.AccountId == accountId && subscription.ActiveUntil > endedBefore)
            .Select(subscription => subscription.ProductId)
            .ToListAsync(cancellationToken);
        foreach (var productId in productIds)
        {
            if (await settingsReader.FindAsync(BillingSettings.SubscriptionShareable(productId), cancellationToken) == true)
            {
                return true;
            }
        }

        return false;
    }
}
