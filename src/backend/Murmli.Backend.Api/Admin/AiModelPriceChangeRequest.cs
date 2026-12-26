namespace Murmli.Backend.Api.Admin;

public sealed record AiModelPriceChangeRequest(AiModelPriceStateRequest? State, AiModelPriceStateRequest? ExpectedState);
