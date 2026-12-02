using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Sync.Extensions;

internal static class MurmliDbContextExtensions
{
    public static void PrepareSyncUnitAttempt(this MurmliDbContext context)
    {
        context.ChangeTracker.Clear();
        context.ChangeTracker.QueryTrackingBehavior = QueryTrackingBehavior.NoTracking;
        context.Database.AutoSavepointsEnabled = false;
    }

    public static Task SetLockTimeoutAsync(this MurmliDbContext context, string setting, CancellationToken cancellationToken = default) =>
        context.Database.ExecuteSqlAsync($"SELECT set_config('lock_timeout', {setting}, true)", cancellationToken);

    public static async Task<SyncScope?> LockScopeAsync(
        this MurmliDbContext context,
        Guid scopeId,
        CancellationToken cancellationToken = default
    ) =>
        (
            await context
                .Set<SyncScope>()
                .FromSql($"SELECT * FROM sync.scopes WHERE id = {scopeId} FOR NO KEY UPDATE")
                .AsTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();

    public static IQueryable<SyncScope> OwnedScopesOf(this MurmliDbContext context, Guid accountId, string scopeKind) =>
        context.Set<SyncScope>().Where(scope => scope.OwnerAccountId == accountId && scope.Kind == scopeKind);

    public static async Task<SyncScope?> LockPersonalScopeAsync(
        this MurmliDbContext context,
        Guid accountId,
        CancellationToken cancellationToken = default
    ) =>
        (
            await context
                .Set<SyncScope>()
                .FromSql($"SELECT * FROM sync.scopes WHERE owner_account_id = {accountId} AND kind = 'personal' FOR NO KEY UPDATE")
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();
}
