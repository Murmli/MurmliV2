namespace Murmli.Backend.Data.Sync;

public class SyncInvitation
{
    public Guid Id { get; set; }

    public Guid ScopeId { get; set; }

    public byte[] SecretHash { get; set; } = [];

    public DateTimeOffset ExpiresAt { get; set; }

    public DateTimeOffset? EndedAt { get; set; }
}
