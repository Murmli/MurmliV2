namespace Murmli.Backend.Api.Admin;

public sealed record AiPauseChangeResponse(bool IsPaused, string Reason, long ChangedAt, string? ChangedBy);
