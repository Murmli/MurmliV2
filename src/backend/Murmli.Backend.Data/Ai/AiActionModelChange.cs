namespace Murmli.Backend.Data.Ai;

public class AiActionModelChange
{
    public required Guid Id { get; init; }

    public required string ActionKind { get; init; }

    // Null once the account is deleted
    public Guid? AccountId { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // Both null if the action had no model before
    public string? OldProvider { get; init; }

    public string? OldModel { get; init; }

    public required string NewProvider { get; init; }

    public required string NewModel { get; init; }
}
