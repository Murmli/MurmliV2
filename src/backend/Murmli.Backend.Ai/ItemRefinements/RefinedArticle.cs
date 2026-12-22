namespace Murmli.Backend.Ai.ItemRefinements;

// A class instead of a record: the generated ToString of a record would print the answer
internal sealed class RefinedArticle
{
    public Guid CommandId { get; init; } = Guid.NewGuid();

    public required string Name { get; init; }

    public required decimal? Quantity { get; init; }

    public required string? Unit { get; init; }

    public required string Category { get; init; }
}
