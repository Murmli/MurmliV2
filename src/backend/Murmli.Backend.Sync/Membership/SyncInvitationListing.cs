namespace Murmli.Backend.Sync.Membership;

public sealed record SyncInvitationListing(string? Rejection, IReadOnlyList<SyncInvitationSummary> Invitations, DateTimeOffset ServerTime);
