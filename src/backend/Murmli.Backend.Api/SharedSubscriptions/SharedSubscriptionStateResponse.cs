namespace Murmli.Backend.Api.SharedSubscriptions;

public sealed record SharedSubscriptionStateResponse(
    string Role,
    string? PayerName,
    bool MayInvite,
    IReadOnlyList<SharedSubscriptionOwnJoinResponse> Joins,
    long ServerTime
);
