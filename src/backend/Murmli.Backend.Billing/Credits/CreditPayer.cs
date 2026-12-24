namespace Murmli.Backend.Billing.Credits;

public sealed class CreditPayer
{
    public required Guid AccountId { get; init; }

    public required Guid PayerAccountId { get; init; }
}
