using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Sync.Configuration;

public sealed class SyncMembershipOptions
{
    [Range(1, 10_000)]
    public int MaxForeignScopesPerAccount { get; set; } = 42;

    [Range(typeof(TimeSpan), "00:01:00", "7.00:00:00")]
    public TimeSpan InvitationLifetime { get; set; } = TimeSpan.FromHours(1);

    [Range(1, 1_000)]
    public int MaxValidInvitationsPerScope { get; set; } = 10;

    [Range(typeof(TimeSpan), "00:00:00", "30.00:00:00")]
    public TimeSpan EndedInvitationRetention { get; set; } = TimeSpan.FromDays(1);
}
