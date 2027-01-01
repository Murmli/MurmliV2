namespace Murmli.Backend.Data.Identity;

public abstract class LockChange
{
    public required Guid Id { get; init; }

    public required Guid AccountId { get; init; }

    public required bool IsLocked { get; init; }

    public required string Reason { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // Null once the account that changed the lock is deleted
    public Guid? AuthorAccountId { get; init; }
}
