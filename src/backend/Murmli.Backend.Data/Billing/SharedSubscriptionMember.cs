namespace Murmli.Backend.Data.Billing;

// The payer has a row too, so one unique index keeps every account in at most one shared subscription
public class SharedSubscriptionMember
{
    public Guid Id { get; set; }

    public Guid SharedSubscriptionId { get; set; }

    public Guid AccountId { get; set; }
}
