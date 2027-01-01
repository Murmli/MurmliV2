namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountSubscriptionsResponse(AdminAccountResponse Account, IReadOnlyList<AdminSubscriptionResponse> Subscriptions);
