namespace Murmli.Backend.Api.Admin;

// The expected model is the one the person saw, null for none
public sealed record AiModelChangeRequest(AiModelChoiceRequest? Model, AiModelChoiceRequest? ExpectedModel);
