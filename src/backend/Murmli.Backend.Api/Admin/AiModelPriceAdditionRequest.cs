namespace Murmli.Backend.Api.Admin;

public sealed record AiModelPriceAdditionRequest(string? Model, AiModelPriceStateRequest? State);
