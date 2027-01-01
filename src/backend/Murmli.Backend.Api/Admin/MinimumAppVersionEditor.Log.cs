using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Admin;

internal sealed partial class MinimumAppVersionEditor
{
    [LoggerMessage(
        EventId = LogEvents.MinimumAppVersionChanged,
        EventName = nameof(LogEvents.MinimumAppVersionChanged),
        Level = LogLevel.Information,
        Message = $"The minimum version of the app on {{{LogProperties.AppPlatform}}} changed from {{{LogProperties.OldMinimumVersion}}} to {{{LogProperties.NewMinimumVersion}}}"
    )]
    private partial void LogMinimumVersionChanged(string appPlatform, string? oldMinimumVersion, string? newMinimumVersion);
}
