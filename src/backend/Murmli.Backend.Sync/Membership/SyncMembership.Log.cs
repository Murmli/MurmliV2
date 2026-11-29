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
}
