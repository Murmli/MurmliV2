using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Sync.Accounts;

// StatusCommand writes the account status and is null as long as the stored one shows this answer or the account has no personal scope
public sealed record SyncAccountAccess(
    bool MayWrite,
    bool MayShare,
    bool MayTakeOverOwnership,
    bool IsLocked,
    SyncServerCommand? StatusCommand
);
