namespace Murmli.Backend.Api.Admin;

public sealed record AdminCreditBookingResponse(
    string Kind,
    string? Cause,
    string? ActionKind,
    int Amount,
    long BookedAt,
    bool IsOrderedByOther,
    string? Reason,
    string? AuthorDisplayName
);
