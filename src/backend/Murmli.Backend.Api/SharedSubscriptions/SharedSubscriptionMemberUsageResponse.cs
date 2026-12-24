namespace Murmli.Backend.Api.SharedSubscriptions;

public sealed record SharedSubscriptionMemberUsageResponse(Guid MemberId, string Name, int UsagePercent);
