namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed record SharedSubscriptionPerson(Guid MemberId, Guid AccountId, string Name);
