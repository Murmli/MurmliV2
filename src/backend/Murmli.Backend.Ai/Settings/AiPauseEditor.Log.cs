using Microsoft.Extensions.Logging;
using Murmli.Backend.Ai.Diagnostics;

namespace Murmli.Backend.Ai.Settings;

public sealed partial class AiPauseEditor
{
    [LoggerMessage(
        EventId = LogEvents.AiPauseChanged,
        EventName = nameof(LogEvents.AiPauseChanged),
        Level = LogLevel.Information,
        Message = "The pause of the AI for all accounts is now {" + LogProperties.IsPaused + "}"
    )]
    private partial void LogPauseChanged(bool isPaused);
}
