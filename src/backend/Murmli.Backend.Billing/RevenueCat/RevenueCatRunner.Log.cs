using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Diagnostics;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed partial class RevenueCatRunner
{
    [LoggerMessage(
        EventId = LogEvents.RevenueCatEventUnreadable,
        EventName = nameof(LogEvents.RevenueCatEventUnreadable),
        Level = LogLevel.Error,
        Message = "The stored event {" + LogProperties.EventRowId + "} of RevenueCat is unreadable and stays"
    )]
    private partial void LogEventUnreadable(Guid eventRowId);

    [LoggerMessage(
        EventId = LogEvents.RevenueCatProcessingInterrupted,
        EventName = nameof(LogEvents.RevenueCatProcessingInterrupted),
        Level = LogLevel.Error,
        Message = "Processing an event or a subscription of RevenueCat was interrupted"
    )]
    private partial void LogProcessingInterrupted(Exception exception);
}
