namespace Murmli.Backend.Data.Billing;

public class CreditBalance
{
    public required Guid AccountId { get; set; }

    public bool IsRefundLocked { get; set; }

    // When the balance last fell below the threshold of the reason credits, kept when it rises again
    public DateTimeOffset? DepletedAt { get; set; }

    public Guid? AccessChangeId { get; set; }
}
