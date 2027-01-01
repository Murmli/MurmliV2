namespace Murmli.Backend.Api.Admin;

public sealed record AccountLockLogEntryResponse(bool IsLocked) : AdminChangeLogEntryResponse;
