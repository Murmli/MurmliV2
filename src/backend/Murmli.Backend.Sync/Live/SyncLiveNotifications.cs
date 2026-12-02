using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Sync.Live;

internal static class SyncLiveNotifications
{
    public const string Channel = "murmli_sync_live";

    // Keeps a payload far below the 8000 bytes Postgres accepts, since Sync:DataTypes:<name>:MaxMembersPerScope has no upper bound
    private const int MaximumAccountIdsPerNudge = 200;

    public static Task NotifyAsync(
        MurmliDbContext context,
        IReadOnlyCollection<Guid> accountIds,
        Guid? originAccountId,
        Guid? originDeviceId,
        CancellationToken cancellationToken = default
    )
    {
        if (accountIds.Count == 0)
        {
            return Task.CompletedTask;
        }

        var origin = $"nudge {Format(originAccountId)} {Format(originDeviceId)}";
        string[] payloads =
        [
            .. accountIds
                .Distinct()
                .Chunk(MaximumAccountIdsPerNudge)
                .Select(chunk => $"{origin} {string.Join(' ', chunk.Select(accountId => accountId.ToString("N")))}"),
        ];
        return SendAsync(context, payloads, cancellationToken);
    }

    public static Task NotifyAccountGoneAsync(MurmliDbContext context, Guid accountId, CancellationToken cancellationToken = default) =>
        SendAsync(context, [$"gone {accountId:N}"], cancellationToken);

    public static async Task<IReadOnlyCollection<Guid>> ReadVisibleAccountIdsAsync(
        MurmliDbContext context,
        SyncScope scope,
        CancellationToken cancellationToken = default
    ) =>
        scope.Kind == SyncScope.PersonalKind
            ? [scope.OwnerAccountId]
            : await context
                .Set<SyncMemberEntry>()
                .Where(entry => entry.ScopeId == scope.Id && entry.State == SyncMemberState.Active && entry.AccountId != null)
                .Select(entry => entry.AccountId!.Value)
                .ToListAsync(cancellationToken);

    private static string Format(Guid? id) => id?.ToString("N") ?? "-";

    private static Task SendAsync(MurmliDbContext context, string[] payloads, CancellationToken cancellationToken) =>
        context.Database.ExecuteSqlAsync($"SELECT pg_notify({Channel}, payload) FROM unnest({payloads}) AS payload", cancellationToken);
}
