namespace Murmli.Backend.Api.Admin;

public sealed record AiModelListResponse(
    int AppliesWithinSeconds,
    IReadOnlyList<AiModelResponse> Models,
    IReadOnlyList<AiModelChangeResponse> Changes
);
