namespace Murmli.Backend.Api.Sharing;

public sealed record InvitationListResponse(IReadOnlyList<InvitationResponse> Invitations, long ServerTime);
