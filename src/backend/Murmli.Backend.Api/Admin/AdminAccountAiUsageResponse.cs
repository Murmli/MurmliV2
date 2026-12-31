namespace Murmli.Backend.Api.Admin;

public sealed record AdminAccountAiUsageResponse(DateOnly From, DateOnly To, long Orders, IReadOnlyList<AdminAccountAiUsageDayResponse> Days);
