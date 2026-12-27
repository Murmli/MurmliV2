namespace Murmli.Backend.Data.Ai;

public class AiProviderKeyChange
{
    public required Guid Id { get; init; }

    public required string Provider { get; init; }

    public required string Name { get; init; }

    public required string LastCharacters { get; init; }

    // Null once the account is deleted
    public Guid? AccountId { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // Null if the change added the key
    public int? OldPosition { get; init; }

    // Null if the change removed the key
    public int? NewPosition { get; init; }
}
