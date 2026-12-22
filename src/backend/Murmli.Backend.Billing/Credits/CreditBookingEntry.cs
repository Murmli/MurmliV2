namespace Murmli.Backend.Billing.Credits;

public sealed record CreditBookingEntry(Guid Id, string Kind, string? Cause, string? ActionKind, int Amount, DateTimeOffset BookedAt);
