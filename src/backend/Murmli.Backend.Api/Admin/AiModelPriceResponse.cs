namespace Murmli.Backend.Api.Admin;

public sealed record AiModelPriceResponse(Guid Id, string Model, AiModelPriceState State);
