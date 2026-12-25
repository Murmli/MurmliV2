namespace Murmli.Backend.Api.Admin;

public sealed record AiUsageDayResponse(DateOnly Day, AiUsageSumResponse Sum, IReadOnlyList<AiUsageGroupResponse> Groups);
