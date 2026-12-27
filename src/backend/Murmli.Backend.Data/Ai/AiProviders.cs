namespace Murmli.Backend.Data.Ai;

public static class AiProviders
{
    public const string Anthropic = "anthropic";

    public static IReadOnlyList<string> All { get; } = [Anthropic];
}
