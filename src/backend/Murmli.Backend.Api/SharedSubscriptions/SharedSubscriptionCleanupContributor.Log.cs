using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionCleanupContributor
{
    [LoggerMessage(
        EventId = LogEvents.SharedSubscriptionJoinExpired,
        EventName = nameof(LogEvents.SharedSubscriptionJoinExpired),
        Level = LogLevel.Information,
        Message = "The join {" + LogProperties.JoinId + "} to a shared subscription expired without an answer"
    )]
    private partial void LogJoinExpired(Guid joinId);
}
