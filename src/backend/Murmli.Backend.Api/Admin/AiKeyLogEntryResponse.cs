namespace Murmli.Backend.Api.Admin;

public sealed record AiKeyLogEntryResponse(string Provider, string Name, string LastCharacters, int? OldPosition, int? NewPosition)
    : AdminChangeLogEntryResponse;
