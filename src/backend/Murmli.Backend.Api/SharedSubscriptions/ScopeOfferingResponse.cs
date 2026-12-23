namespace Murmli.Backend.Api.SharedSubscriptions;

// Without recipients for a member, which learns neither who they are nor how many
public sealed record ScopeOfferingResponse(IReadOnlyList<SharedSubscriptionMemberResponse>? Recipients);
