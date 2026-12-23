namespace Murmli.Backend.Api.SharedSubscriptions;

public sealed record SharedSubscriptionJoinRequest(string? Secret, bool? Consent);
