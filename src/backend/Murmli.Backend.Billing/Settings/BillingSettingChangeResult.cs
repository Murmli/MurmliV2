namespace Murmli.Backend.Billing.Settings;

// The state belongs only to Stored
public sealed record BillingSettingChangeResult(BillingSettingChangeStatus Status, BillingSettingState? State = null);
