namespace Murmli.Backend.Ai.Settings;

internal sealed class AiSettings
{
    // In the order in which they are used
    public required IReadOnlyList<UsableAiKey> Keys { get; init; }

    // By the key of the kind of action, one without a model is missing
    public required IReadOnlyDictionary<string, AiModelChoice> Models { get; init; }
}
