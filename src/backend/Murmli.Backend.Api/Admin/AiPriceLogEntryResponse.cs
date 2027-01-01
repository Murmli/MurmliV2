namespace Murmli.Backend.Api.Admin;

public sealed record AiPriceLogEntryResponse(string Model, AiModelPriceState? OldState, AiModelPriceState? NewState) : AdminChangeLogEntryResponse;
