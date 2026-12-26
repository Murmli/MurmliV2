using Thinktecture;

namespace Murmli.Backend.Billing.Settings;

[SmartEnum<string>]
public partial class BillingSettingKind
{
    public static readonly BillingSettingKind Integer = new("integer");

    public static readonly BillingSettingKind Duration = new("duration");

    public static readonly BillingSettingKind Boolean = new("boolean");
}
