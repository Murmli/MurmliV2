using System.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Diagnostics;
using Murmli.Backend.Sync.Extensions;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Sync.Processing;

internal sealed class SyncChangeReader(
    MurmliDbContext context,
    SyncDataTypeRegistry registry,
    TimeProvider timeProvider,
    IOptions<SyncOptions> options
)
{
    public static bool HasPersonalScope(IReadOnlyList<SyncScopeHead> heads) => heads.Count > 0 && heads[0].Kind == SyncScope.PersonalKind;

    public static bool IsAccountBeingDeleted(IReadOnlyList<SyncScopeHead> heads) => heads.Count > 0 && heads[0].IsAccountBeingDeleted;

    public static IReadOnlyList<SyncScopeHead> GetVisibleHeads(IReadOnlyList<SyncScopeHead> heads, IReadOnlyList<SyncDataType> listed)
    {
        var visibleKinds = listed.Where(dataType => dataType.IsScopeRoot).Select(dataType => dataType.ScopeKind).ToArray();
        return [.. heads.Where(head => head.Kind == SyncScope.PersonalKind || visibleKinds.Contains(head.Kind, StringComparer.Ordinal))];
    }

    public async Task<IReadOnlyList<SyncScopeHead>> ReadHeadsAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var personal = context
            .Set<SyncScope>()
            .Where(scope => scope.OwnerAccountId == accountId && scope.Kind == SyncScope.PersonalKind)
            .Select(scope => new { scope.Id, scope.Kind, scope.Version, scope.Epoch, scope.TombstoneFloor });
        var shared = context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.AccountId == accountId && entry.State == SyncMemberState.Active)
            .Join(
                context.Set<SyncScope>(),
                entry => entry.ScopeId,
                scope => scope.Id,
                (entry, scope) => new { scope.Id, scope.Kind, scope.Version, scope.Epoch, scope.TombstoneFloor }
            );
        var heads = await personal
            .Concat(shared)
            .Select(head => new SyncScopeHead(
                head.Id,
                head.Kind,
                head.Version,
                head.Epoch,
                head.TombstoneFloor,
                context.Set<DatabaseIdentity>().Select(identity => identity.Value).First(),
                context.Set<User>().Any(user => user.Id == accountId && user.DeletionStartedAt != null)
            ))
            .ToListAsync(cancellationToken);
        return [.. heads.OrderBy(head => head.Kind != SyncScope.PersonalKind).ThenBy(head => head.Id, BigEndianGuidComparer.Instance)];
    }

    public bool IsUnchanged(SyncToken token, IReadOnlyList<SyncScopeHead> heads) =>
        token.Scopes.Count == heads.Count
        && heads.All(head =>
            head.DatabaseIdentity == token.DatabaseIdentity
            && token.Scopes.Contains(new SyncTokenScope(head.Id, head.Epoch, head.Version))
        );

    public Task<SyncWrittenResponse?> ReadAsync(
        Guid accountId,
        SyncToken? token,
        bool tokenSent,
        IReadOnlyList<SyncDataType> listed,
        IReadOnlyList<SyncCommandOutcome> outcomes,
        SyncResponseEncoding acceptedEncoding,
        CancellationToken cancellationToken = default
    )
    {
        var stream = new MemoryStream();
        return context
            .Database.CreateExecutionStrategy()
            .ExecuteAsync(
                attemptCancellationToken =>
                    ReadSnapshotAsync(accountId, token, tokenSent, listed, outcomes, acceptedEncoding, stream, attemptCancellationToken),
                cancellationToken
            );
    }

    private static (long? KnownVersion, string? FullStateReason) GetKnownVersion(
        SyncScopeHead head,
        IReadOnlyList<SyncTokenScope> tokenScopes
    ) =>
        FindTokenScope(tokenScopes, head.Id) switch
        {
            null => (null, SyncFullStateReason.UnknownScope),
            { } known when known.Epoch != head.Epoch => (null, SyncFullStateReason.Epoch),
            { } known when known.Version < head.TombstoneFloor => (null, SyncFullStateReason.BelowFloor),
            { } known when known.Version > head.Version => (null, SyncFullStateReason.AheadOfServer),
            { } known => (known.Version, null),
        };

    // A binary search instead of a dictionary, which colliding forged ids would flood; TryDecode guarantees the order
    private static SyncTokenScope? FindTokenScope(IReadOnlyList<SyncTokenScope> tokenScopes, Guid scopeId)
    {
        var lower = 0;
        var upper = tokenScopes.Count - 1;
        while (lower <= upper)
        {
            var middle = lower + (upper - lower) / 2;
            var comparison = BigEndianGuidComparer.Instance.Compare(tokenScopes[middle].ScopeId, scopeId);
            if (comparison == 0)
            {
                return tokenScopes[middle];
            }

            if (comparison < 0)
            {
                lower = middle + 1;
            }
            else
            {
                upper = middle - 1;
            }
        }

        return null;
    }

    // A merge instead of Distinct, which colliding forged ids would flood; equal ids end up adjacent
    private static List<Guid> GetRemovedScopeIds(
        IReadOnlyList<SyncTokenScope> tokenScopes,
        IReadOnlyList<SyncCommandOutcome> outcomes,
        IReadOnlySet<Guid> presentScopeIds
    )
    {
        var targetScopeIds = outcomes
            // The device keeps and resends failed and accepted commands, so their target scopes must stay on it
            .Where(outcome => outcome.Status != SyncResultStatus.Failed && outcome.Status != SyncResultStatus.Accepted)
            .Select(outcome => outcome.Target)
            .OfType<SyncCommandTarget>()
            .Select(target => target.ScopeId)
            .Order(BigEndianGuidComparer.Instance)
            .ToArray();
        var removedScopeIds = new List<Guid>();
        var tokenIndex = 0;
        var targetIndex = 0;
        while (tokenIndex < tokenScopes.Count || targetIndex < targetScopeIds.Length)
        {
            var takesToken =
                targetIndex == targetScopeIds.Length
                || (
                    tokenIndex < tokenScopes.Count
                    && BigEndianGuidComparer.Instance.Compare(tokenScopes[tokenIndex].ScopeId, targetScopeIds[targetIndex]) <= 0
                );
            var scopeId = takesToken ? tokenScopes[tokenIndex++].ScopeId : targetScopeIds[targetIndex++];
            if (!presentScopeIds.Contains(scopeId) && (removedScopeIds.Count == 0 || removedScopeIds[^1] != scopeId))
            {
                removedScopeIds.Add(scopeId);
            }
        }

        return removedScopeIds;
    }

    private static bool IsRootDeleteNotApplied(SyncScopeHead head, IReadOnlyList<SyncCommandOutcome> outcomes) =>
        outcomes.Any(outcome =>
            outcome.Status != SyncResultStatus.Applied && outcome.Target is { IsRootDelete: true } target && target.ScopeId == head.Id
        );

    private async Task<SyncWrittenResponse?> ReadSnapshotAsync(
        Guid accountId,
        SyncToken? token,
        bool tokenSent,
        IReadOnlyList<SyncDataType> listed,
        IReadOnlyList<SyncCommandOutcome> outcomes,
        SyncResponseEncoding acceptedEncoding,
        MemoryStream stream,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        stream.SetLength(0);
        await using var transaction = await context.Database.BeginTransactionAsync(IsolationLevel.RepeatableRead, cancellationToken);
        var heads = await ReadHeadsAsync(accountId, cancellationToken);
        if (!HasPersonalScope(heads) || IsAccountBeingDeleted(heads))
        {
            return null;
        }

        var visibleHeads = GetVisibleHeads(heads, listed);
        var coversAllReason =
            token is null ? (tokenSent ? SyncFullStateReason.UnreadableToken : SyncFullStateReason.NoToken)
            : token.DatabaseIdentity != heads[0].DatabaseIdentity ? SyncFullStateReason.DatabaseIdentity
            : null;
        var coversAllScopes = coversAllReason is not null;
        var tokenScopes = coversAllScopes ? [] : token!.Scopes;
        var listedNames = listed.Select(dataType => dataType.Name).ToArray();
        var scopeStates = new Dictionary<Guid, (long? KnownVersion, string? FullStateReason)>();
        foreach (var head in visibleHeads)
        {
            var (knownVersion, fullStateReason) =
                coversAllReason is not null ? (null, coversAllReason)
                : IsRootDeleteNotApplied(head, outcomes) ? (null, SyncFullStateReason.RootDeleteNotApplied)
                : GetKnownVersion(head, tokenScopes);
            if (knownVersion < head.Version && await HasTooManyDeletionsAsync(head, knownVersion.Value, listedNames, cancellationToken))
            {
                knownVersion = null;
                fullStateReason = SyncFullStateReason.TooManyDeletions;
            }

            scopeStates.Add(head.Id, (knownVersion, fullStateReason));
        }

        var includedTargets = visibleHeads.ToDictionary(head => head.Id, _ => new List<SyncCommandTarget>());
        foreach (var outcome in outcomes)
        {
            if (
                outcome.Status != SyncResultStatus.Applied
                && outcome.Target is { } target
                && scopeStates.TryGetValue(target.ScopeId, out var state)
                && state.KnownVersion is not null
                && listedNames.Contains(target.DataType)
            )
            {
                includedTargets[target.ScopeId].Add(target);
            }
        }

        var removedScopeIds = GetRemovedScopeIds(token?.Scopes ?? [], outcomes, heads.Select(head => head.Id).ToHashSet());
        var ownRemovalScopeIds = removedScopeIds.Count == 0 ? [] : await ReadOwnRemovalScopeIdsAsync(accountId, removedScopeIds, cancellationToken);
        IReadOnlyList<SyncRemovedScope> removedScopes =
        [
            .. removedScopeIds.Select(scopeId => new SyncRemovedScope(
                scopeId,
                Array.BinarySearch(ownRemovalScopeIds, scopeId, BigEndianGuidComparer.Instance) >= 0
            )),
        ];

        // Responses without a full state stay uncompressed against BREACH (docs/sync.md "Kompression")
        using var response = new SyncResponseWriter(
            stream,
            options.Value,
            acceptedEncoding == SyncResponseEncoding.Gzip && scopeStates.Values.Any(state => state.FullStateReason is not null)
                ? SyncResponseEncoding.Gzip
                : SyncResponseEncoding.Identity
        );

        response.WriteStart(outcomes);
        foreach (var head in visibleHeads)
        {
            var (knownVersion, fullStateReason) = scopeStates[head.Id];
            await WriteScopeAsync(
                response,
                accountId,
                head,
                knownVersion,
                fullStateReason,
                includedTargets[head.Id],
                listed,
                listedNames,
                cancellationToken
            );
        }

        var written = response.WriteEnd(removedScopes, coversAllScopes, visibleHeads, timeProvider.GetUtcNowInMilliseconds());
        await transaction.CommitAsync(cancellationToken);
        return written;
    }

    private async Task<Guid[]> ReadOwnRemovalScopeIdsAsync(Guid accountId, List<Guid> removedScopeIds, CancellationToken cancellationToken)
    {
        var scopeIds = removedScopeIds.ToArray();
        var ownRootDeletes = context
            .Set<ProcessedSyncCommand>()
            .Where(command =>
                command.AccountId == accountId
                // Literals, so the partial index ix_processed_commands_root_deletes applies
                && command.Kind == EF.Constant(SyncCommandKind.Delete.Key)
                && command.Status == SyncResultStatus.Applied
                && command.RecordId == command.ScopeId
                && scopeIds.Contains(command.ScopeId)
            )
            .Select(command => command.ScopeId);
        var departures = context
            .Set<SyncDeparture>()
            .Where(departure => departure.AccountId == accountId && scopeIds.Contains(departure.ScopeId))
            .Select(departure => departure.ScopeId);
        var ownRemovals = await ownRootDeletes.Concat(departures).ToListAsync(cancellationToken);
        return ownRemovals.Order(BigEndianGuidComparer.Instance).ToArray();
    }

    private async Task<bool> HasTooManyDeletionsAsync(
        SyncScopeHead head,
        long knownVersion,
        string[] listedNames,
        CancellationToken cancellationToken
    )
    {
        var threshold = registry.GetDeletionThreshold(head.Kind);
        var count = await context
            .Set<SyncTombstone>()
            .Where(tombstone => tombstone.ScopeId == head.Id && tombstone.Version > knownVersion && listedNames.Contains(tombstone.DataType))
            .Take(int.CreateSaturating(threshold + 1L))
            .CountAsync(cancellationToken);
        return count > threshold;
    }

    private async Task WriteScopeAsync(
        SyncResponseWriter response,
        Guid accountId,
        SyncScopeHead head,
        long? knownVersion,
        string? fullStateReason,
        List<SyncCommandTarget> includedTargets,
        IReadOnlyList<SyncDataType> listed,
        string[] listedNames,
        CancellationToken cancellationToken
    )
    {
        if (knownVersion == head.Version && includedTargets.Count == 0)
        {
            return;
        }

        var afterVersion = knownVersion ?? 0;
        response.WriteScopeStart(head, fullStateReason);
        var written = new HashSet<(string DataType, Guid Id)>();
        foreach (var dataType in listed.Where(dataType => dataType.ScopeKind == head.Kind))
        {
            var includedIds = includedTargets
                .Where(target => target.DataType == dataType.Name)
                .Select(target => target.RecordId)
                .Distinct()
                .ToArray();
            // No record has a version above its scope's, so without included ids nothing is left to read
            if (afterVersion == head.Version && includedIds.Length == 0)
            {
                continue;
            }

            var writtenIds = new HashSet<Guid>();
            await dataType.WriteRecordsAsync(context, head.Id, afterVersion, includedIds, response.Json, writtenIds, cancellationToken);
            written.UnionWith(writtenIds.Select(id => (dataType.Name, id)));
        }

        response.WriteDeletedRecordsStart();
        if (knownVersion < head.Version)
        {
            var tombstones = context
                .Set<SyncTombstone>()
                .Where(tombstone => tombstone.ScopeId == head.Id && tombstone.Version > afterVersion && listedNames.Contains(tombstone.DataType))
                .OrderBy(tombstone => tombstone.Version)
                .Select(tombstone => new { tombstone.DataType, tombstone.RecordId })
                .AsAsyncEnumerable();
            await foreach (var tombstone in tombstones.WithCancellation(cancellationToken))
            {
                response.WriteDeletedRecord(tombstone.DataType, tombstone.RecordId);
                written.Add((tombstone.DataType, tombstone.RecordId));
            }
        }

        foreach (var target in includedTargets)
        {
            if (written.Add((target.DataType, target.RecordId)))
            {
                response.WriteDeletedRecord(target.DataType, target.RecordId);
            }
        }

        response.WriteScopeEnd(head.Kind == SyncScope.PersonalKind ? [] : await ReadMembersAsync(head.Id, accountId, cancellationToken));
    }

    private async Task<IReadOnlyList<SyncMember>> ReadMembersAsync(Guid scopeId, Guid accountId, CancellationToken cancellationToken)
    {
        var rows = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scopeId)
            .OrderBy(entry => entry.CreatedAt)
            .ThenBy(entry => entry.Id)
            .Select(entry => new
            {
                entry.Id,
                entry.Name,
                entry.Role,
                entry.State,
                IsOwn = entry.AccountId == accountId,
                IsOffered = entry.OwnershipOfferedAt != null,
            })
            .ToListAsync(cancellationToken);
        var viewerIsOwner = rows.Any(row => row.IsOwn && row.Role == SyncMemberRole.Owner.Key);
        return
        [
            .. rows.Select(row => new SyncMember(
                row.Id,
                row.Name,
                row.Role,
                row.State.Key,
                row.IsOwn,
                OwnershipOffered: row.IsOffered && (row.IsOwn || viewerIsOwner)
            )),
        ];
    }
}
