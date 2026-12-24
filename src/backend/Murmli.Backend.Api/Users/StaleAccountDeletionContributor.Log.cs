using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Users;

internal sealed partial class StaleAccountDeletionContributor
{
    [LoggerMessage(
        EventId = LogEvents.StaleAccountDeletionCompleted,
        EventName = nameof(LogEvents.StaleAccountDeletionCompleted),
        Level = LogLevel.Information,
        Message = "Completed the stale deletion of the user {" + LogProperties.UserId + "}"
    )]
    private partial void LogStaleAccountDeletionCompleted(Guid userId);

    [LoggerMessage(
        EventId = LogEvents.StaleAccountDeletionDeferred,
        EventName = nameof(LogEvents.StaleAccountDeletionDeferred),
        Level = LogLevel.Warning,
        Message = "Deferred the stale deletion of the user {" + LogProperties.UserId + "} to the next run because a scope or a shared subscription stayed locked"
    )]
    private partial void LogStaleAccountDeletionDeferred(Guid userId);
}
