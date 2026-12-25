namespace Murmli.Backend.Data.Billing;

public class CreditCorrection
{
    public required Guid BookingId { get; init; }

    public required string Reason { get; init; }

    // Null once the account that corrected is deleted
    public Guid? AuthorAccountId { get; init; }
}
