using System.Diagnostics.CodeAnalysis;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Npgsql;

namespace Murmli.Backend.Sync.Live;

public static class SyncLiveNotifications
{
    public const string Channel = "murmli_sync_live";

    private const string NudgeKind = "nudge";

    private const string AccountGoneKind = "gone";

    private const string ProbeKind = "probe";

    private const string NoOrigin = "-";

    private const string IdFormat = "N";

    // LISTEN takes no parameters; unquoted, Postgres folds the identifier to the lower case channel pg_notify uses
    private const string ListenCommand = "LISTEN " + Channel;

    // Keeps a payload far below the 8000 bytes Postgres accepts, since Sync:DataTypes:<name>:MaxMembersPerScope has no upper bound
    private const int MaximumAccountIdsPerNudge = 200;

    public static async Task ListenAsync(NpgsqlConnection connection, CancellationToken cancellationToken = default)
    {
        await using var command = new NpgsqlCommand(ListenCommand, connection);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public static async Task SendProbeAsync(NpgsqlConnection connection, Guid instanceId, Guid probeId, CancellationToken cancellationToken = default)
    {
        await using var command = new NpgsqlCommand("SELECT pg_notify(@channel, @payload)", connection);
        command.Parameters.Add(new NpgsqlParameter("channel", Channel));
        command.Parameters.Add(new NpgsqlParameter("payload", $"{ProbeKind} {instanceId.ToString(IdFormat)} {probeId.ToString(IdFormat)}"));
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public static bool TryParse(string payload, [NotNullWhen(true)] out SyncLiveMessage? message)
    {
        message = payload.Split(' ') switch
        {
            [NudgeKind, var originAccountId, var originDeviceId, .. var accountIds]
                when accountIds.Length > 0
                    && TryParseOptionalId(originAccountId, out var originAccount)
                    && TryParseOptionalId(originDeviceId, out var originDevice)
                    && TryParseIds(accountIds, out var accounts) => new SyncLiveNudge(accounts, originAccount, originDevice),
            [AccountGoneKind, var accountId] when TryParseId(accountId, out var account) => new SyncLiveAccountGone(account),
            [ProbeKind, var instanceId, var probeId] when TryParseId(instanceId, out var instance) && TryParseId(probeId, out var probe) =>
                new SyncLiveProbe(instance, probe),
            _ => null,
        };
        return message is not null;
    }

    internal static Task NotifyAsync(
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

        var origin = $"{NudgeKind} {Format(originAccountId)} {Format(originDeviceId)}";
        string[] payloads =
        [
            .. accountIds
                .Distinct()
                .Chunk(MaximumAccountIdsPerNudge)
                .Select(chunk => $"{origin} {string.Join(' ', chunk.Select(accountId => accountId.ToString(IdFormat)))}"),
        ];
        return SendAsync(context, payloads, cancellationToken);
    }

    internal static Task NotifyAccountGoneAsync(MurmliDbContext context, Guid accountId, CancellationToken cancellationToken = default) =>
        SendAsync(context, [$"{AccountGoneKind} {accountId.ToString(IdFormat)}"], cancellationToken);

    internal static async Task<IReadOnlyCollection<Guid>> ReadVisibleAccountIdsAsync(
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

    private static string Format(Guid? id) => id?.ToString(IdFormat) ?? NoOrigin;

    private static bool TryParseId(string text, out Guid id) => Guid.TryParseExact(text, IdFormat, out id);

    private static bool TryParseOptionalId(string text, out Guid? id)
    {
        if (text == NoOrigin)
        {
            id = null;
            return true;
        }

        var parsed = TryParseId(text, out var value);
        id = parsed ? value : null;
        return parsed;
    }

    private static bool TryParseIds(string[] texts, out Guid[] ids)
    {
        ids = new Guid[texts.Length];
        for (var index = 0; index < texts.Length; index++)
        {
            if (!TryParseId(texts[index], out ids[index]))
            {
                return false;
            }
        }

        return true;
    }

    private static Task SendAsync(MurmliDbContext context, string[] payloads, CancellationToken cancellationToken) =>
        context.Database.ExecuteSqlAsync($"SELECT pg_notify({Channel}, payload) FROM unnest({payloads}) AS payload", cancellationToken);
}
