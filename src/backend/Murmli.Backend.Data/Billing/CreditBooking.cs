namespace Murmli.Backend.Data.Billing;

public class CreditBooking
{
    public required Guid Id { get; set; }

    public required Guid AccountId { get; set; }

    public required string OperationId { get; set; }

    public required CreditBookingKind Kind { get; set; }

    public CreditExpiryCause? Cause { get; set; }

    public CreditActionKind? ActionKind { get; set; }

    public required int Amount { get; set; }

    public required DateTimeOffset BookedAt { get; set; }
}
