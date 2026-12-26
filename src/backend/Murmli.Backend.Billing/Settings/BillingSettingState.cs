namespace Murmli.Backend.Billing.Settings;

public sealed record BillingSettingState(
    string Name,
    BillingSettingKind Kind,
    string Minimum,
    string Maximum,
    string Value,
    string? StoredValue,
    bool IsValid
);
