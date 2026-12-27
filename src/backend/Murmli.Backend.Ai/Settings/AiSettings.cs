namespace Murmli.Backend.Ai.Settings;

internal sealed class AiSettings
{
    // In the order in which they are used
    public required IReadOnlyList<UsableAiKey> Keys { get; init; }
}
