namespace Murmli.Backend.Billing.Credits;

// Without a name once the account that corrected is deleted
public sealed record CreditCorrectionEntry(int Amount, string Reason, DateTimeOffset BookedAt, string? CorrectedBy);
