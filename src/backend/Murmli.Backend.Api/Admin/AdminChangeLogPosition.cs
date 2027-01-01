namespace Murmli.Backend.Api.Admin;

internal sealed record AdminChangeLogPosition(DateTimeOffset ChangedAt, Guid Id);
