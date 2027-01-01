namespace Murmli.Backend.Api.Admin;

public sealed record AiLockLogEntryResponse(bool IsLocked) : AdminChangeLogEntryResponse;
