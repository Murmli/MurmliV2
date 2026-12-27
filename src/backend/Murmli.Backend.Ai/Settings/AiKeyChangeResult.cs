namespace Murmli.Backend.Ai.Settings;

// The key belongs only to an added one, the reason only to NotAccepted
public sealed record AiKeyChangeResult(AiSettingsChangeStatus Status, AiKeyInfo? Key = null, string? Reason = null);
