namespace Murmli.Backend.Ai.Settings;

// The old model is null for the first one of an action; the name is null once the account is deleted
public sealed record AiModelChangeInfo(
    string ActionKind,
    AiModelChoice? OldModel,
    AiModelChoice NewModel,
    DateTimeOffset ChangedAt,
    string? ChangedBy
);
