namespace Murmli.Backend.Api.Admin;

public sealed record BillingSettingLogEntryResponse(string SettingName, string? ValueKind, string? OldValue, string NewValue)
    : AdminChangeLogEntryResponse;
