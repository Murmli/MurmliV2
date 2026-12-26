namespace Murmli.Backend.Billing.Credits;

public enum CreditCorrectionResult
{
    Booked,
    AlreadyBooked,
    NotCovered,
    RefundLocked,
    AccountGone,
}
