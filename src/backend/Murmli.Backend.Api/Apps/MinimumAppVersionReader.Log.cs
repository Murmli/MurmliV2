using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Apps;

internal sealed partial class MinimumAppVersionReader
{
    [LoggerMessage(
        EventId = LogEvents.MinimumAppVersionsUnreadable,
        EventName = nameof(LogEvents.MinimumAppVersionsUnreadable),
        Level = LogLevel.Warning,
        Message = "The minimum versions of the app cannot be read, until then no request is rejected because of its version"
    )]
    private partial void LogMinimumVersionsUnreadable(Exception exception);
}
