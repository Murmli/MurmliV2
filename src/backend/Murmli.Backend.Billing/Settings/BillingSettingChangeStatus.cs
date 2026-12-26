namespace Murmli.Backend.Billing.Settings;

public enum BillingSettingChangeStatus
{
    Stored,
    ValueInvalid,
    SettingNotFound,
    Conflict,
    AccountGone,
}
