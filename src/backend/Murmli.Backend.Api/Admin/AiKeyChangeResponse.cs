namespace Murmli.Backend.Api.Admin;

public sealed record AiKeyChangeResponse(
    string Provider,
    string Name,
    string LastCharacters,
    int? OldPosition,
    int? NewPosition,
    long ChangedAt,
    string? ChangedBy
);
