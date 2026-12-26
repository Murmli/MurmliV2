namespace Murmli.Backend.Api.Admin;

// Nullable, since a missing amount would otherwise arrive as 0, a valid price
public sealed record AiModelPriceStateRequest(DateOnly? ValidFrom, decimal? InputPerMillionTokens, decimal? OutputPerMillionTokens);
