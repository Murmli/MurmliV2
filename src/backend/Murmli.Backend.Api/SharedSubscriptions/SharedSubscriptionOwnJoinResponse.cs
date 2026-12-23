namespace Murmli.Backend.Api.SharedSubscriptions;

public sealed record SharedSubscriptionOwnJoinResponse(Guid JoinId, string? PayerName, string State);
