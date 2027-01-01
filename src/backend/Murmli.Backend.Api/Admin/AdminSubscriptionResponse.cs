namespace Murmli.Backend.Api.Admin;

public sealed record AdminSubscriptionResponse(
    string? ProductId,
    string? Status,
    long PeriodStartsAt,
    long? PeriodEndsAt,
    long? PaidPeriodStartsAt,
    long? PaidPeriodEndsAt,
    long? RefundedPeriodStartsAt,
    bool IsActive,
    string? AutoRenewalStatus,
    bool IsListed,
    bool IsSandbox,
    long FetchedAt
);
