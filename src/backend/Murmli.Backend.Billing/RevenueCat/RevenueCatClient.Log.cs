using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Diagnostics;

namespace Murmli.Backend.Billing.RevenueCat;

internal sealed partial class RevenueCatClient
{
    [LoggerMessage(
        EventId = LogEvents.RevenueCatRequestFailed,
        EventName = nameof(LogEvents.RevenueCatRequestFailed),
        Message = "RevenueCat did not answer a request for the account {" + LogProperties.UserId + "} as expected: {" + LogProperties.Reason + "}"
    )]
    private partial void LogRequestFailed(LogLevel level, Guid userId, string reason);
}
