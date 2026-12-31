namespace Murmli.Backend.Api.Admin;

public sealed record AiPauseChangeRequest(bool? IsPaused, string? Reason);
