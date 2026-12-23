namespace Murmli.Backend.Api.SharedSubscriptions;

public sealed record ScopeOfferResponse(Guid ScopeId, string Kind, string Label, string SenderName, bool IsDeclined, long ExpiresAt);
