namespace Murmli.Backend.Ai.Settings;

// The name is null once the account is deleted
public sealed record AiPauseChangeInfo(bool IsPaused, string Reason, DateTimeOffset ChangedAt, string? ChangedBy);
