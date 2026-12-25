namespace Murmli.Backend.Data.Ai;

public class AiModelPrice
{
    public required Guid Id { get; init; }

    public required string Model { get; init; }

    public required DateOnly ValidFrom { get; set; }

    // Both amounts are US dollars
    public required decimal InputPerMillionTokens { get; set; }

    public required decimal OutputPerMillionTokens { get; set; }
}
