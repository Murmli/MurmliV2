namespace Murmli.Backend.Ai.Settings;

public static class AiKeyFormat
{
    private const int MinimumLength = 20;

    private const int MaximumLength = 500;

    private const int VisibleCharacters = 4;

    private const string AnthropicKeyStart = "sk-ant-";

    // Wider than the keys of today: only what no key can contain is refused, the provider decides about the rest.
    // An unpaired double quote makes the SDK throw before it calls the provider
    public static bool IsKey(string? value) =>
        value is { Length: >= MinimumLength and <= MaximumLength } && value.All(character => character is >= '!' and <= '~' and not (',' or '"'));

    public static bool ContainsKey(string text) => text.Contains(AnthropicKeyStart, StringComparison.OrdinalIgnoreCase);

    // Start values can be short: the first character always stays hidden, so none is ever shown whole
    public static string GetLastCharacters(string key) => key[Math.Max(1, key.Length - VisibleCharacters)..];
}
