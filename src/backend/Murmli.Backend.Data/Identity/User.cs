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
}
