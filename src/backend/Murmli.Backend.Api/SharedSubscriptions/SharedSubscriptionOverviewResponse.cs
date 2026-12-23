using Murmli.Backend.Api.Sharing;

namespace Murmli.Backend.Api.SharedSubscriptions;

public sealed record SharedSubscriptionOverviewResponse(
    IReadOnlyList<InvitationResponse> Invitations,
    IReadOnlyList<SharedSubscriptionWaitingJoinResponse> Joins,
    IReadOnlyList<SharedSubscriptionMemberUsageResponse> Members,
    int OwnUsagePercent,
    int FormerMembersUsagePercent,
    long ServerTime
);
