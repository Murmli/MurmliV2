namespace Murmli.Backend.Api.Admin;

public sealed record AiModelPriceState(DateOnly ValidFrom, decimal InputPerMillionTokens, decimal OutputPerMillionTokens);
