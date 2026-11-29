namespace Murmli.Backend.Api.Sharing;

public sealed record InvitationResponse(Guid InvitationId, long ExpiresAt);
