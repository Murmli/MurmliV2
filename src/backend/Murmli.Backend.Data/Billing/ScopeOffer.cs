namespace Murmli.Backend.Data.Billing;

public class ScopeOffer
{
    public Guid ScopeId { get; set; }

    public Guid RecipientMemberId { get; set; }

    public Guid SenderMemberId { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    public ScopeOfferAnswer? Answer { get; set; }
}
