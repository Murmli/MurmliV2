namespace Murmli.Backend.Api.Admin;

public sealed record AdminChangeLogResponse(IReadOnlyList<AdminChangeLogEntryResponse> Entries, string? NextCursor);
