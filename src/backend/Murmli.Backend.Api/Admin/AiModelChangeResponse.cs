namespace Murmli.Backend.Api.Admin;

public sealed record AiModelChangeResponse(
    string ActionKind,
    AiModelChoiceResponse? OldModel,
    AiModelChoiceResponse NewModel,
    long ChangedAt,
    string? ChangedBy
);
