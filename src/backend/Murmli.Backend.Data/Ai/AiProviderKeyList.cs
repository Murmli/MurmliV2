namespace Murmli.Backend.Data.Ai;

// Exists from the first key or start value on and is never deleted: while it exists, no start values are stored again
public class AiProviderKeyList
{
    public required string Provider { get; init; }

    // Counts the changes of the keys, so that two changes based on the same list never both succeed
    public required int Version { get; set; }
}
