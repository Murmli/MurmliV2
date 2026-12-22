namespace Murmli.Backend.Api.Credits;

public sealed record CreditBookingListResponse(IReadOnlyList<CreditBookingResponse> Bookings, string? NextCursor);
