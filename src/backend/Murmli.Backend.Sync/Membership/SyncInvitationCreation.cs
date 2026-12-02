namespace Murmli.Backend.Sync.Membership;

public sealed record SyncInvitationCreation(string? Rejection, Guid InvitationId, DateTimeOffset ExpiresAt);
