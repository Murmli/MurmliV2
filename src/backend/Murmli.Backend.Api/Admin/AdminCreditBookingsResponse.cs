namespace Murmli.Backend.Api.Admin;

public sealed record AdminCreditBookingsResponse(AdminAccountResponse Account, IReadOnlyList<AdminCreditBookingResponse> Bookings, string? NextCursor);
