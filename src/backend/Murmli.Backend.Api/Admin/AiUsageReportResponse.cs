namespace Murmli.Backend.Api.Admin;

public sealed record AiUsageReportResponse(
    DateOnly From,
    DateOnly To,
    AiUsageSumResponse Total,
    IReadOnlyList<AiUsageDayResponse> Days,
    IReadOnlyList<AiUsageGroupResponse> Groups
);
