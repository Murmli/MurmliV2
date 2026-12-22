namespace Murmli.Backend.Data.Ai;

public class ItemRefinement
{
    public required Guid ItemId { get; set; }

    public required Guid OrderId { get; set; }

    public Guid? AccountId { get; set; }

    public required DateTimeOffset CheckedChangedAt { get; set; }

    public required DateTimeOffset NextAttemptAt { get; set; }

    public required int FailedAttempts { get; set; }

    public string? Articles { get; set; }
}
