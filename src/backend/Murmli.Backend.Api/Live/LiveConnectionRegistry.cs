using System.Diagnostics.CodeAnalysis;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.Live;

internal sealed class LiveConnectionRegistry(IOptions<SyncOptions> options)
{
    private readonly int maximumConnectionsPerAccount = options.Value.Live.MaxConnectionsPerAccount;

    private readonly Lock gate = new();

    // Keyed by the account the server resolved; device ids are chosen by devices and only compared within the short list of one account
    private readonly Dictionary<Guid, List<LiveConnection>> connectionsByAccount = [];

    public bool TryRegister(Guid accountId, Guid deviceId, [NotNullWhen(true)] out LiveConnection? connection)
    {
        LiveConnection? replaced;
        lock (gate)
        {
            if (!connectionsByAccount.TryGetValue(accountId, out var connections))
            {
                connections = [];
                connectionsByAccount.Add(accountId, connections);
            }

            var replacedIndex = connections.FindIndex(existing => existing.DeviceId == deviceId);
            if (replacedIndex < 0 && connections.Count >= maximumConnectionsPerAccount)
            {
                connection = null;
                return false;
            }

            replaced = replacedIndex < 0 ? null : connections[replacedIndex];
            if (replaced is not null)
            {
                connections.RemoveAt(replacedIndex);
            }

            connection = new LiveConnection(accountId, deviceId);
            connections.Add(connection);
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
}
