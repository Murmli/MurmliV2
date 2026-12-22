namespace Murmli.Backend.Billing.Credits;

internal sealed record CreditOperation(Guid AccountId, string Id, Guid BookingId, DateTimeOffset BookedAt);
