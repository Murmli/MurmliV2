namespace Murmli.Backend.Billing.Credits;

// A correction without a name once the account that corrected is deleted
public sealed record OwnCreditBookingEntry(CreditBookingEntry Booking, bool IsOrderedByOther, string? CorrectionReason, string? CorrectedBy);
