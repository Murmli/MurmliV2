namespace Murmli.Backend.Data.Apps;

public class MinimumAppVersionChange
{
    public required Guid Id { get; init; }

    public required string Platform { get; init; }

    // Null once the account is deleted
    public Guid? AccountId { get; init; }

    public string? OldVersion { get; init; }

    public string? NewVersion { get; init; }

    public required string Reason { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }
}
