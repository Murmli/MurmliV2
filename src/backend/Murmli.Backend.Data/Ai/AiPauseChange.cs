namespace Murmli.Backend.Data.Ai;

public class AiPauseChange
{
    public required Guid Id { get; init; }

    // Null once the account is deleted
    public Guid? AccountId { get; init; }

    public required bool IsPaused { get; init; }

    public required string Reason { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }
}
