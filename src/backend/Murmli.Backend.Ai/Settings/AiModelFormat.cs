namespace Murmli.Backend.Ai.Settings;

public static class AiModelFormat
{
    private const int MaximumLength = 200;

    // The model is stored and shown in clear text, a key pasted into the wrong field must not end up there. PostgreSQL text cannot store '\0'
    public static string? FindModel(string? text) =>
        text?.Trim() is { Length: > 0 and <= MaximumLength } trimmed && !trimmed.Contains('\0') && !AiKeyFormat.ContainsKey(trimmed)
            ? trimmed
            : null;
}
