using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class SecondAccountNameContributor : ISyncAccountNameContributor
{
    public SyncServerCommand CreateCommand(SyncAccountName accountName) =>
        throw new InvalidOperationException("The start validation rejects a second account name contributor before any account gets a name.");
}
