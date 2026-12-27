namespace Murmli.Backend.Ai.Settings;

// The reason belongs only to NotAccepted
public sealed record AiModelChangeResult(AiSettingsChangeStatus Status, string? Reason = null);
