namespace Murmli.Backend.Api.Admin;

// The price belongs only to Stored and is missing there after a deletion
internal sealed record AiModelPriceChangeResult(AiModelPriceChangeStatus Status, AiModelPriceResponse? Price = null);
