using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionInvitations
{
    [LoggerMessage(
        EventId = LogEvents.SharedSubscriptionInvitationCreated,
        EventName = nameof(LogEvents.SharedSubscriptionInvitationCreated),
        Level = LogLevel.Information,
        Message = "Created the invitation {"
            + LogProperties.InvitationId
            + "} to the shared subscription {"
            + LogProperties.SharedSubscriptionId
            + "}"
    )]
    private partial void LogInvitationCreated(Guid invitationId, Guid sharedSubscriptionId);
}
