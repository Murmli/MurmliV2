namespace Murmli.Backend.Sync.Membership;

public sealed record SyncInvitationPreview(string? Rejection, string Kind, string Label, string OwnerName, bool IsMember);
