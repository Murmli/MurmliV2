namespace Murmli.Backend.Api.Admin;

public sealed record AiModelResponse(string ActionKind, AiModelChoiceResponse? Model);
