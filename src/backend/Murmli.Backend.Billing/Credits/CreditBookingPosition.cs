namespace Murmli.Backend.Billing.Credits;

public sealed record CreditBookingPosition(DateTimeOffset BookedAt, Guid Id);
