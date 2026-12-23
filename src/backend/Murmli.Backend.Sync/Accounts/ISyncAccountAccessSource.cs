namespace Murmli.Backend.Sync.Accounts;

public interface ISyncAccountAccessSource
{
    // Also called in transactions that hold the lock of a scope: only plain reads through the MurmliDbContext, no lock and no write
    Task<SyncAccountAccess> ReadAsync(Guid accountId, CancellationToken cancellationToken = default);
}
