namespace Murmli.Backend.Api.Admin;

public sealed record AiModelPriceListResponse(
    IReadOnlyList<AiModelPriceResponse> Prices,
    IReadOnlyList<AiModelPriceChangeResponse> Changes,
    IReadOnlyList<string> AnsweredModels,
    IReadOnlyList<string> ConfiguredModels
);
