namespace Murmli.Backend.Api.Admin;

public sealed record AiModelPriceChangeResponse(
    string Model,
    AiModelPriceState? OldState,
    AiModelPriceState? NewState,
    long ChangedAt,
    string? ChangedBy
);
