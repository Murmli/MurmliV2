namespace Murmli.Backend.Api.Admin;

// A class instead of a record: the generated ToString of a record would print the key
public sealed class AiKeyAdditionRequest
{
    public string? Provider { get; init; }

    public string? Name { get; init; }

    public string? Key { get; init; }

    // All keys of the provider in the order the person saw
    public IReadOnlyList<Guid>? ExpectedKeyIds { get; init; }
}
