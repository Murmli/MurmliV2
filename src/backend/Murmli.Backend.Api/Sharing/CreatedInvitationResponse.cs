namespace Murmli.Backend.Api.Sharing;

public sealed record CreatedInvitationResponse(Guid InvitationId, string Link, long ExpiresAt);
