using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionMembership
{
    [LoggerMessage(
        EventId = LogEvents.SharedSubscriptionOperationCompleted,
        EventName = nameof(LogEvents.SharedSubscriptionOperationCompleted),
        Level = LogLevel.Information,
        Message = "The operation {"
            + LogProperties.OperationKind
            + "} on the invitation {"
            + LogProperties.InvitationId
            + "} or the join {"
            + LogProperties.JoinId
            + "} of a shared subscription ended with the reason {"
            + LogProperties.Reason
            + "}"
    )]
    private partial void LogOperationCompleted(string operationKind, Guid? invitationId, Guid? joinId, string? reason);
}
