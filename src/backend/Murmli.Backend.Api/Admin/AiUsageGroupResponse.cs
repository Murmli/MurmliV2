namespace Murmli.Backend.Api.Admin;

public sealed record AiUsageGroupResponse(string Model, string ActionKind, AiUsageSumResponse Sum);
