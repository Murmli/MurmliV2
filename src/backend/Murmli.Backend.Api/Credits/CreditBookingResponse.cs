namespace Murmli.Backend.Api.Credits;

public sealed record CreditBookingResponse(string Kind, string? Cause, string? ActionKind, int Amount, long BookedAt);
