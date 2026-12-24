namespace Murmli.Backend.Data.Billing;

public class Subscription
{
    public required Guid AccountId { get; set; }

    // Id at RevenueCat, also stored for a second account after a transfer
    public required string Id { get; set; }

    public string? ProductId { get; set; }

    public required string Environment { get; set; }

    // Text of RevenueCat, null once it no longer lists the subscription for the account
    public string? Status { get; set; }

    public bool GivesAccess { get; set; }

    public string? AutoRenewalStatus { get; set; }

    public DateTimeOffset PeriodStartsAt { get; set; }

    public DateTimeOffset? PeriodEndsAt { get; set; }

    public DateTimeOffset? PaidPeriodStartsAt { get; set; }

    public DateTimeOffset? PaidPeriodEndsAt { get; set; }

    public DateTimeOffset? RefundedPeriodStartsAt { get; set; }

    public DateTimeOffset? ActiveUntil { get; set; }

    public string? ManagementUrl { get; set; }

    public DateTimeOffset FetchedAt { get; set; }
}
