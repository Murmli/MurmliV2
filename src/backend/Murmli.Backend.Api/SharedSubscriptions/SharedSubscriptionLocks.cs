using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal static class SharedSubscriptionLocks
{
    // Conflicts with the deletion marker, so no account opens or joins a shared subscription or asks to join one after its deletion has begun
    public static async Task<bool> LockActiveAccountAsync(this MurmliDbContext context, Guid accountId, CancellationToken cancellationToken = default) =>
        (
            await context
                .Database.SqlQuery<Guid>(
                    $"SELECT id AS \"Value\" FROM identity.users WHERE id = {accountId} AND deletion_started_at IS NULL FOR NO KEY UPDATE"
                )
                .ToListAsync(cancellationToken)
        ).Count > 0;

    public static async Task<SharedSubscription?> LockSharedSubscriptionAsync(
        this MurmliDbContext context,
        Guid sharedSubscriptionId,
        CancellationToken cancellationToken = default
    ) =>
        (
            await context
                .Set<SharedSubscription>()
                .FromSql($"SELECT * FROM billing.shared_subscriptions WHERE id = {sharedSubscriptionId} FOR NO KEY UPDATE")
                .AsNoTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();

    public static async Task<SharedSubscription?> LockSharedSubscriptionOfPayerAsync(
        this MurmliDbContext context,
        Guid payerAccountId,
        CancellationToken cancellationToken = default
    ) =>
        (
            await context
                .Set<SharedSubscription>()
                .FromSql($"SELECT * FROM billing.shared_subscriptions WHERE payer_account_id = {payerAccountId} FOR NO KEY UPDATE")
                .AsNoTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();
}
