namespace Murmli.Backend.Data.Billing;

public class RevenueCatDeletion
{
    public Guid AccountId { get; set; }

    public DateTimeOffset DeletedAt { get; set; }
}
