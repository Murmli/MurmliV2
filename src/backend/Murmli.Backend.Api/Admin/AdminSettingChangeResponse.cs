namespace Murmli.Backend.Api.Admin;

public sealed record AdminSettingChangeResponse(string? OldValue, string NewValue, long ChangedAt, string? ChangedBy);
