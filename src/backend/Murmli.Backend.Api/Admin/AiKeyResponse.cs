namespace Murmli.Backend.Api.Admin;

public sealed record AiKeyResponse(Guid Id, string Provider, string Name, string LastCharacters, bool IsReadable);
