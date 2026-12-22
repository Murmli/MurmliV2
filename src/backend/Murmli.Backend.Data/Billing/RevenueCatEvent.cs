namespace Murmli.Backend.Data.Billing;

public class RevenueCatEvent
{
    public Guid Id { get; set; }

    public string? EventId { get; set; }

    public byte[]? Body { get; set; }

    public DateTimeOffset ReceivedAt { get; set; }

    public DateTimeOffset? NextAttemptAt { get; set; }
}
