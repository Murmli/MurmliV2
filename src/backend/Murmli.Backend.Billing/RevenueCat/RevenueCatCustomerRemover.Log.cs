using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Diagnostics;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed partial class RevenueCatCustomerRemover
{
    [LoggerMessage(
        EventId = LogEvents.RevenueCatCustomerUnknown,
        EventName = nameof(LogEvents.RevenueCatCustomerUnknown),
        Level = LogLevel.Warning,
        Message = "An event of RevenueCat names the account {"
            + LogProperties.UserId
            + "}, which is unknown or being deleted and has no note about a deletion at RevenueCat, so nothing is deleted there"
    )]
    private partial void LogCustomerUnknown(Guid userId);
}
