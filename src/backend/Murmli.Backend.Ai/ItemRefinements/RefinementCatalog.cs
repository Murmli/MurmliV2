namespace Murmli.Backend.Ai.ItemRefinements;

public sealed record RefinementCatalog(string ItemDataType, IReadOnlyCollection<string> Units, IReadOnlyCollection<string> Categories);
