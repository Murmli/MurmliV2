using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Subscriptions;

internal sealed partial class RevenueCatService
{
    [LoggerMessage(
        EventId = LogEvents.RevenueCatRunInterrupted,
        EventName = nameof(LogEvents.RevenueCatRunInterrupted),
        Level = LogLevel.Error,
        Message = "Processing the events and subscriptions of RevenueCat was interrupted"
    )]
    private partial void LogRevenueCatRunInterrupted(Exception exception);
}
