namespace Murmli.Backend.Ai.Settings;

public sealed record AiKeyOverview(IReadOnlyList<AiKeyInfo> Keys, IReadOnlyList<AiKeyChangeInfo> Changes);
