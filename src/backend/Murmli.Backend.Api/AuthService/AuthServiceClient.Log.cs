using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.AuthService;

internal sealed partial class AuthServiceClient
{
    [LoggerMessage(
        EventId = LogEvents.AuthUserDeletionFailed,
        EventName = nameof(LogEvents.AuthUserDeletionFailed),
        Level = LogLevel.Error,
        Message = "Deleting the user in the auth service failed, status code {" + LogProperties.StatusCode + "}"
    )]
    private partial void LogUserDeletionFailed(int? statusCode, Exception? exception = null);

    [LoggerMessage(
        EventId = LogEvents.AppleNotificationFailed,
        EventName = nameof(LogEvents.AppleNotificationFailed),
        Level = LogLevel.Error,
        Message = "Processing a notification from Apple in the auth service failed, status code {" + LogProperties.StatusCode + "}"
    )]
    private partial void LogAppleNotificationFailed(int? statusCode, Exception? exception = null);
}
