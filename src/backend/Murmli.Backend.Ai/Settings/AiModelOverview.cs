namespace Murmli.Backend.Ai.Settings;

public sealed record AiModelOverview(IReadOnlyList<AiModelInfo> Models, IReadOnlyList<AiModelChangeInfo> Changes);
