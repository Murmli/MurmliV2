using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Data.Ai;

public class AiUsage
{
    public required Guid Id { get; set; }

    public required Guid OrderId { get; set; }

    public required CreditActionKind ActionKind { get; set; }

    public required string Model { get; set; }

    public required long InputTokens { get; set; }

    public required long OutputTokens { get; set; }

    public required DateTimeOffset AnsweredAt { get; set; }
}
