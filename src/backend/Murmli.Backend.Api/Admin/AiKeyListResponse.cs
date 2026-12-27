namespace Murmli.Backend.Api.Admin;

public sealed record AiKeyListResponse(
    int AppliesWithinSeconds,
    IReadOnlyList<AiKeyResponse> Keys,
    IReadOnlyList<AiKeyChangeResponse> Changes
);
