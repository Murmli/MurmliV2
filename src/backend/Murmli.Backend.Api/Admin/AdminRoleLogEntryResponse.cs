namespace Murmli.Backend.Api.Admin;

public sealed record AdminRoleLogEntryResponse(bool IsGranted) : AdminChangeLogEntryResponse;
