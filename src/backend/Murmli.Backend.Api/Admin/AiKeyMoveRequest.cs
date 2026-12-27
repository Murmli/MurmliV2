namespace Murmli.Backend.Api.Admin;

public sealed class AiKeyMoveRequest
{
    public int? Position { get; init; }

    // All keys of the provider in the order the person saw
    public IReadOnlyList<Guid>? ExpectedKeyIds { get; init; }
}
