namespace Murmli.Backend.Ai.Settings;

// A class instead of a record: the generated ToString of a record would print the key
internal sealed class UsableAiKey
{
    public required Guid Id { get; init; }

    public required int Position { get; init; }

    public required string Value { get; init; }
}
