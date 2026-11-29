using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Sync.Membership;

internal static class SyncMemberEntries
{
    public static async Task<int> EndAsync(
        MurmliDbContext context,
        SyncDataTypeRegistry registry,
        SyncScope scope,
        IReadOnlyCollection<Guid> entryIds,
        CancellationToken cancellationToken = default
    )
    {
        if (entryIds.Count == 0)
        {
            return 0;
        }

        var ended = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scope.Id && entryIds.Contains(entry.Id) && entry.State == SyncMemberState.Active)
            .ExecuteUpdateAsync(
                setters =>
                    setters
                        .SetProperty(entry => entry.State, SyncMemberState.Former)
                        .SetProperty(entry => entry.OwnershipOfferedAt, (DateTimeOffset?)null),
                cancellationToken
            );
        await DeleteUnreferencedFormerAsync(context, registry, scope, entryIds, cancellationToken);
        return ended;
    }

    public static async Task<int> DeleteUnreferencedFormerAsync(
        MurmliDbContext context,
        SyncDataTypeRegistry registry,
        SyncScope scope,
        IReadOnlyCollection<Guid> entryIds,
        CancellationToken cancellationToken = default
    )
    {
        var referencedIds = new HashSet<Guid>();
        foreach (var dataType in registry.GetOfKind(scope.Kind))
        {
            referencedIds.UnionWith(await dataType.ReadReferencedMemberIdsAsync(context, scope.Id, entryIds, cancellationToken));
        }

        Guid[] unreferencedIds = [.. entryIds.Where(entryId => !referencedIds.Contains(entryId))];
        return unreferencedIds.Length == 0
            ? 0
            : await context
                .Set<SyncMemberEntry>()
                .Where(entry => entry.ScopeId == scope.Id && unreferencedIds.Contains(entry.Id) && entry.State == SyncMemberState.Former)
                .ExecuteDeleteAsync(cancellationToken);
    }
}
