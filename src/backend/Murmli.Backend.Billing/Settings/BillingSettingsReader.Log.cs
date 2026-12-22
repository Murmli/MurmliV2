using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Diagnostics;

namespace Murmli.Backend.Billing.Settings;

public sealed partial class BillingSettingsReader
{
    [LoggerMessage(
        EventId = LogEvents.BillingSettingInvalid,
        EventName = nameof(LogEvents.BillingSettingInvalid),
        Level = LogLevel.Error,
        Message = "The billing setting {" + LogProperties.SettingName + "} has no valid entry in the database, its default applies"
    )]
    private partial void LogSettingInvalid(string settingName);

    [LoggerMessage(
        EventId = LogEvents.BillingSettingWithoutDefault,
        EventName = nameof(LogEvents.BillingSettingWithoutDefault),
        Level = LogLevel.Error,
        Message = "The entry of the billing setting {" + LogProperties.SettingName + "} is ignored, the configuration names no default for it"
    )]
    private partial void LogSettingWithoutDefault(string settingName);
}
