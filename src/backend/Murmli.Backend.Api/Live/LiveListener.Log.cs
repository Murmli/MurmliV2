using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Live;

internal sealed partial class LiveListener
{
    [LoggerMessage(
        EventId = LogEvents.LiveListenerStarted,
        EventName = nameof(LogEvents.LiveListenerStarted),
        Level = LogLevel.Information,
        Message = "The live listener listens for sync notifications"
    )]
    private partial void LogStarted();

    [LoggerMessage(
        EventId = LogEvents.LiveListenerReconnected,
        EventName = nameof(LogEvents.LiveListenerReconnected),
        Level = LogLevel.Information,
        Message = "The live listener listens for sync notifications again after {" + LogProperties.OutageDurationMilliseconds + "} ms without a connection"
    )]
    private partial void LogReconnected(long outageDurationMilliseconds);

    [LoggerMessage(
        EventId = LogEvents.LiveListenerConnectionLost,
        EventName = nameof(LogEvents.LiveListenerConnectionLost),
        Level = LogLevel.Warning,
        Message = "The live listener lost its connection and reconnects"
    )]
    private partial void LogConnectionLost(Exception? exception);

    [LoggerMessage(
        EventId = LogEvents.LiveListenerSelfCheckMissed,
        EventName = nameof(LogEvents.LiveListenerSelfCheckMissed),
        Level = LogLevel.Warning,
        Message = "The live listener missed its own probe within the self-check timeout"
    )]
    private partial void LogSelfCheckMissed();
}
