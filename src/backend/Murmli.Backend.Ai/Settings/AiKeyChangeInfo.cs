namespace Murmli.Backend.Ai.Settings;

// The old position is null for an added key, the new one for a removed key; the name is null once the account is deleted
public sealed record AiKeyChangeInfo(
    string Provider,
    string Name,
    string LastCharacters,
    int? OldPosition,
    int? NewPosition,
    DateTimeOffset ChangedAt,
    string? ChangedBy
);
