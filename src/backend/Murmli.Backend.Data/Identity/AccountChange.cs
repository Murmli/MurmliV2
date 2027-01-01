namespace Murmli.Backend.Data.Identity;

public abstract class AccountChange
{
    public required Guid Id { get; init; }

    public required Guid AccountId { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // Null once the account that made the change is deleted
    public Guid? AuthorAccountId { get; init; }
}
