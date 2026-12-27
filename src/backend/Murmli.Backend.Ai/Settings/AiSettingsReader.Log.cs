using Microsoft.Extensions.Logging;
using Murmli.Backend.Ai.Diagnostics;

namespace Murmli.Backend.Ai.Settings;

internal sealed partial class AiSettingsReader
{
    [LoggerMessage(
        EventId = LogEvents.AiKeyUnreadable,
        EventName = nameof(LogEvents.AiKeyUnreadable),
        Level = LogLevel.Warning,
        Message = "The AI key number {" + LogProperties.KeyNumber + "} cannot be decrypted and is not used"
    )]
    private partial void LogKeyUnreadable(int keyNumber);
}
