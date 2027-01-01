namespace Murmli.Backend.Api.Admin;

public sealed record AdminSubscriptionRefreshResponse(
    bool SubscriptionChanged,
    AdminAccountResponse Account,
    IReadOnlyList<AdminSubscriptionResponse> Subscriptions
);
