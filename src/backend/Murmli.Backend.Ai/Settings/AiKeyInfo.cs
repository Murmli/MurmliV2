namespace Murmli.Backend.Ai.Settings;

// Not readable means encrypted with a lost key ring: the key stays unused until a person adds it again
public sealed record AiKeyInfo(Guid Id, string Provider, string Name, string LastCharacters, bool IsReadable);
