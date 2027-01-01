namespace Murmli.Backend.Api.Admin;

public sealed record AiPauseResponse(bool IsPaused, int AppliesWithinSeconds, IReadOnlyList<AiPauseChangeResponse> Changes);
