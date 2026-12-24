namespace Murmli.Backend.Data.Billing;

public class SharedSubscriptionJoin
{
    public Guid Id { get; set; }

    // Null once the shared subscription is gone
    public Guid? SharedSubscriptionId { get; set; }

    public Guid AccountId { get; set; }

    public SharedSubscriptionJoinState State { get; set; } = SharedSubscriptionJoinState.Waiting;

    // For a waiting join the time of its expiry, otherwise when it ended
    public DateTimeOffset EndsAt { get; set; }
}
