using Microsoft.Extensions.Logging;
using Murmli.Backend.Sync.Diagnostics;

namespace Murmli.Backend.Sync.Membership;

public sealed partial class SyncMembership
{
    [LoggerMessage(
        EventId = LogEvents.SyncInvitationCreated,
        EventName = nameof(LogEvents.SyncInvitationCreated),
        Level = LogLevel.Information,
        Message = "Created the invitation {" + LogProperties.InvitationId + "} to the sync scope {" + LogProperties.ScopeId + "}"
    )]
    private partial void LogInvitationCreated(Guid invitationId, Guid scopeId);

    [LoggerMessage(
        EventId = LogEvents.SyncInvitationUsed,
        EventName = nameof(LogEvents.SyncInvitationUsed),
        Level = LogLevel.Information,
        Message = "The invitation {"
            + LogProperties.InvitationId
            + "} to the sync scope {"
            + LogProperties.ScopeId
            + "} was used for {"
            + LogProperties.OperationKind
            + "} with the status {"
            + LogProperties.Status
            + "} and the reason {"
            + LogProperties.Reason
            + "}"
    )]
    private partial void LogInvitationUsed(string operationKind, Guid? invitationId, Guid? scopeId, string status, string? reason);

    [LoggerMessage(
        EventId = LogEvents.SyncMembershipOperationRejected,
        EventName = nameof(LogEvents.SyncMembershipOperationRejected),
        Level = LogLevel.Information,
        Message = "The membership operation {"
            + LogProperties.OperationId
            + "} of the kind {"
            + LogProperties.OperationKind
            + "} on the sync scope {"
            + LogProperties.ScopeId
            + "} was rejected with the reason {"
            + LogProperties.Reason
            + "}"
    )]
    private partial void LogMembershipOperationRejected(Guid operationId, string operationKind, Guid scopeId, string reason);
}
