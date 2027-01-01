namespace Murmli.Backend.Api.Admin;

public sealed record AiPauseLogEntryResponse(bool IsPaused) : AdminChangeLogEntryResponse;
