namespace Murmli.Backend.Api.Sharing;

public sealed record InvitationPreviewResponse(string Kind, string Label, string OwnerName, bool IsMember);
