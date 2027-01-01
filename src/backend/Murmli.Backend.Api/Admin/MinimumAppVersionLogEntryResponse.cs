namespace Murmli.Backend.Api.Admin;

public sealed record MinimumAppVersionLogEntryResponse(string Platform, string? OldVersion, string? NewVersion) : AdminChangeLogEntryResponse;
