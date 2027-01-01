namespace Murmli.Backend.Api.Admin;

public sealed record AiModelLogEntryResponse(string ActionKind, AiModelChoiceResponse? OldModel, AiModelChoiceResponse NewModel)
    : AdminChangeLogEntryResponse;
