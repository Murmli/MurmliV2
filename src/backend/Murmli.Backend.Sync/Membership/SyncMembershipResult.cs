namespace Murmli.Backend.Sync.Membership;

public sealed record SyncMembershipResult(string Status, string? Reason, Guid? ScopeId);
