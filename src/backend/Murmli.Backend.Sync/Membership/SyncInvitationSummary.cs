namespace Murmli.Backend.Sync.Membership;

public sealed record SyncInvitationSummary(Guid InvitationId, DateTimeOffset ExpiresAt);
