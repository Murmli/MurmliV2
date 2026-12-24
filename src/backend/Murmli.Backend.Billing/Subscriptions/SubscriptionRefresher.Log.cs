using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Diagnostics;

namespace Murmli.Backend.Billing.Subscriptions;

public sealed partial class SubscriptionRefresher
{
    [LoggerMessage(
        EventId = LogEvents.SubscriptionQuotaMissing,
        EventName = nameof(LogEvents.SubscriptionQuotaMissing),
        Level = LogLevel.Error,
        Message = "A paid subscription period gets no quota, the billing setting {" + LogProperties.SettingName + "} is missing"
    )]
    private partial void LogSubscriptionQuotaMissing(string settingName);

    [LoggerMessage(
        EventId = LogEvents.QuotaGrantedToOtherAccount,
        EventName = nameof(LogEvents.QuotaGrantedToOtherAccount),
        Level = LogLevel.Error,
        Message = "A subscription of the user {" + LogProperties.UserId + "} gets no quota, another account got the one of this period"
    )]
    private partial void LogQuotaGrantedToOtherAccount(Guid userId);
}
