namespace Murmli.Backend.Billing.Credits;

// Without an account once the one that ordered is deleted
public sealed record CreditUsage(Guid? OrderingAccountId, long Amount);
