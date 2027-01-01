namespace Murmli.Backend.Ai.Settings;

public sealed record AiPauseOverview(bool IsPaused, IReadOnlyList<AiPauseChangeInfo> Changes);
