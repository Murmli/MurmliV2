namespace Murmli.Backend.Data.Ai;

public class AiProviderKey
{
    public required Guid Id { get; init; }

    public required string Provider { get; init; }

    public required string Name { get; init; }

    public required string ProtectedKey { get; init; }

    public required string LastCharacters { get; init; }

    // Starts at 1 without gaps per provider
    public required int Position { get; set; }
}
