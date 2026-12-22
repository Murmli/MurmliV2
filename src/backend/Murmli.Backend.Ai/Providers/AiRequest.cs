using System.Text.Json;

namespace Murmli.Backend.Ai.Providers;

// A class instead of a record: the generated ToString of a record would print the input
internal sealed class AiRequest
{
    public required string Instructions { get; init; }

    public required string Input { get; init; }

    public required IReadOnlyDictionary<string, JsonElement> OutputSchema { get; init; }

    public required int MaxOutputTokens { get; init; }
}
