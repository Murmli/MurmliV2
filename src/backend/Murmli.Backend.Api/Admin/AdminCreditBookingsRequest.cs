namespace Murmli.Backend.Api.Admin;

public sealed record AdminCreditBookingsRequest(Guid? AccountId, string? Cursor);
