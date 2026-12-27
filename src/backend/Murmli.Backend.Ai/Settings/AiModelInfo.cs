using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Ai.Settings;

// Without a model the action fails until a person chooses one
public sealed record AiModelInfo(CreditActionKind ActionKind, AiModelChoice? Model);
