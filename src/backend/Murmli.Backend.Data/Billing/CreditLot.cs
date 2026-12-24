namespace Murmli.Backend.Data.Billing;

public class CreditLot
{
    public required Guid Id { get; set; }

    public required Guid AccountId { get; set; }

    public required CreditBookingKind Kind { get; set; }

    public required int Amount { get; set; }

    public string? SubscriptionId { get; set; }

    public DateTimeOffset? PeriodStartsAt { get; set; }

    public int Remaining { get; set; }

    public DateTimeOffset? ExpiresAt { get; set; }

    public DateTimeOffset? ExpiredAt { get; set; }

    public required DateTimeOffset CreatedAt { get; set; }
}
