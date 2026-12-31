namespace Murmli.Backend.Data.Identity;

public class AdminRoleChange
{
    public required Guid Id { get; init; }

    public required Guid AccountId { get; init; }

    public required bool IsGranted { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // Null once the account that changed the role is deleted
    public Guid? AuthorAccountId { get; init; }
}
