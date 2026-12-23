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
            + "}, the join {"
            + LogProperties.JoinId
            + "} or the member {"
            + LogProperties.MemberId
            + "} of a shared subscription ended with the reason {"
            + LogProperties.Reason
            + "}"
    )]
    private partial void LogOperationCompleted(string operationKind, Guid? invitationId, Guid? joinId, Guid? memberId, string? reason);

    [LoggerMessage(
        EventId = LogEvents.SharedSubscriptionDissolved,
        EventName = nameof(LogEvents.SharedSubscriptionDissolved),
        Level = LogLevel.Information,
        Message = "Dissolved the shared subscription {" + LogProperties.SharedSubscriptionId + "} for the reason {" + LogProperties.Reason + "}"
    )]
    private partial void LogDissolved(Guid sharedSubscriptionId, SharedSubscriptionDissolutionReason reason);
}
