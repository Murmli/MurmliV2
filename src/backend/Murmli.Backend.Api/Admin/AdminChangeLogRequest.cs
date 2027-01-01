namespace Murmli.Backend.Api.Admin;

public sealed record AdminChangeLogRequest(string? Area, Guid? ChangedByAccountId, string? Cursor);
