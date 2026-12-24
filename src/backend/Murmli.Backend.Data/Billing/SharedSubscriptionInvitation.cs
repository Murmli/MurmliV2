namespace Murmli.Backend.Data.Billing;

public class SharedSubscriptionInvitation
{
    public Guid Id { get; set; }

    public Guid SharedSubscriptionId { get; set; }

    public byte[] SecretHash { get; set; } = [];

    public DateTimeOffset ExpiresAt { get; set; }

    public bool IsRevoked { get; set; }
}
