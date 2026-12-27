namespace Murmli.Backend.Data.Ai;

public class AiActionModel
{
    // The key of a CreditActionKind, as text: a row of a newer version must not break reading
    public required string ActionKind { get; init; }

    public required string Provider { get; set; }

    public required string Model { get; set; }
}
