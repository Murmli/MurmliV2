namespace Murmli.Backend.Data.Billing;

public class CreditBalance
{
    public required Guid AccountId { get; set; }

    public bool IsRefundLocked { get; set; }
}
