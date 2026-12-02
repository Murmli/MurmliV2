using System.Diagnostics;
using System.Diagnostics.CodeAnalysis;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.Live;

internal sealed class LiveConnectionRegistry(IOptions<SyncOptions> options, ApiTelemetry telemetry)
{
    private readonly int maximumConnectionsPerAccount = options.Value.Live.MaxConnectionsPerAccount;

    private readonly TimeSpan goneAccountRetention = options.Value.Live.MaxDuration + options.Value.Live.MaxDurationSpread;

    private readonly Lock gate = new();

    // Keyed by the account the server resolved; device ids are chosen by devices and only compared within the short list of one account
    private readonly Dictionary<Guid, List<LiveConnection>> connectionsByAccount = [];

    // A connect that read its account before the deletion marker can register after the gone notification
    private readonly Dictionary<Guid, long> goneAccountTimestamps = [];

    public bool TryRegister(
        Guid accountId,
        Guid deviceId,
        [NotNullWhen(true)] out LiveConnection? connection,
        [NotNullWhen(false)] out string? rejection
    )
    {
        LiveConnection? replaced;
        lock (gate)
        {
            RemoveExpiredGoneAccounts();
            if (goneAccountTimestamps.ContainsKey(accountId))
            {
                (connection, rejection) = (null, LiveConnectionRejection.AccountGone);
                return false;
            }

            if (!connectionsByAccount.TryGetValue(accountId, out var connections))
            {
                connections = [];
                connectionsByAccount.Add(accountId, connections);
            }

            var replacedIndex = connections.FindIndex(existing => existing.DeviceId == deviceId);
            if (replacedIndex < 0 && connections.Count >= maximumConnectionsPerAccount)
            {
                (connection, rejection) = (null, LiveConnectionRejection.ConnectionLimit);
                return false;
            }

            replaced = replacedIndex < 0 ? null : connections[replacedIndex];
            if (replaced is not null)
            {
                connections.RemoveAt(replacedIndex);
            }

            connection = new LiveConnection(accountId, deviceId, telemetry);
            connections.Add(connection);
            rejection = null;
        }

        replaced?.End(LiveConnectionEnd.Replaced);
        return true;
    }

    public void Unregister(LiveConnection connection)
    {
        lock (gate)
        {
            if (
                connectionsByAccount.TryGetValue(connection.AccountId, out var connections)
                && connections.Remove(connection)
                && connections.Count == 0
            )
            {
                connectionsByAccount.Remove(connection.AccountId);
            }
        }
    }

    public void Nudge(Guid accountId, Guid? exceptDeviceId)
    {
        LiveConnection[] nudged;
        lock (gate)
        {
            if (!connectionsByAccount.TryGetValue(accountId, out var connections))
            {
                return;
            }

            nudged = [.. connections.Where(connection => connection.DeviceId != exceptDeviceId)];
        }

        foreach (var connection in nudged)
        {
            connection.Nudge();
        }
    }

    public void EndAccount(Guid accountId, string end)
    {
        List<LiveConnection>? ended;
        lock (gate)
        {
            RemoveExpiredGoneAccounts();
            goneAccountTimestamps[accountId] = Stopwatch.GetTimestamp();
            connectionsByAccount.Remove(accountId, out ended);
        }

        foreach (var connection in ended ?? [])
        {
            connection.End(end);
        }
    }

    public LiveConnection[] Snapshot()
    {
        lock (gate)
        {
            return [.. connectionsByAccount.Values.SelectMany(connections => connections)];
        }
    }

    private void RemoveExpiredGoneAccounts()
    {
        foreach (var (accountId, goneTimestamp) in goneAccountTimestamps)
        {
            if (Stopwatch.GetElapsedTime(goneTimestamp) >= goneAccountRetention)
            {
                goneAccountTimestamps.Remove(accountId);
            }
        }
    }
}
