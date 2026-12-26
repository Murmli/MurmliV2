namespace Murmli.Backend.Billing.Settings;

public sealed record BillingSettingChangeEntry(string? OldValue, string NewValue, DateTimeOffset ChangedAt, string? ChangedBy);
