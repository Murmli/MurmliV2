namespace Murmli.Backend.Data.Identity;

public class User
{
    public required Guid Id { get; set; }

    public required string AuthUserId { get; set; }

    public required DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? DeletionStartedAt { get; set; }

    public DateOnly? LastRequestOn { get; set; }

    public string? DisplayName { get; set; }

    public DateTimeOffset? DisplayNameConfirmedAt { get; set; }

    public DateOnly? DisplayNameChangedOn { get; set; }

    public int? DisplayNameChangeCount { get; set; }

    public string[] Roles { get; set; } = [];

    public bool IsAiLocked { get; set; }

    public bool IsLocked { get; set; }

    // What arrived at the server until then is never ordered from the AI. Set with every change of one of the locks
    public DateTimeOffset? AiExcludedUntil { get; set; }
}
