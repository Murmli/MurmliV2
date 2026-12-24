namespace Murmli.Backend.Data.Billing;

public class CreditBookingLot
{
    public required Guid BookingId { get; set; }

    public required Guid LotId { get; set; }

    public required int Amount { get; set; }
}
