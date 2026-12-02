using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Sync.Accounts;

public interface ISyncAccountNameContributor
{
    SyncServerCommand CreateCommand(SyncAccountName accountName);
}
