namespace Murmli.Backend.Sync.Accounts;

public sealed record SyncAccountName(Guid AccountId, Guid PersonalScopeId, string DisplayName, bool IsConfirmed);
