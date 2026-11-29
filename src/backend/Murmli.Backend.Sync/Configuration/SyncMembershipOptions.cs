using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Sync.Configuration;

public sealed class SyncMembershipOptions
{
    [Range(typeof(TimeSpan), "00:01:00", "7.00:00:00")]
    public TimeSpan InvitationLifetime { get; set; } = TimeSpan.FromHours(1);

    [Range(1, 1_000)]
    public int MaxValidInvitationsPerScope { get; set; } = 10;
}
