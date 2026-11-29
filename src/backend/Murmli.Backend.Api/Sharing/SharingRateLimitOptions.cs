using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Api.Sharing;

internal sealed class SharingRateLimitOptions
{
    [Range(1, 1_000_000)]
    public int InvitationsPerHour { get; set; } = 20;

    [Range(1, 1_000_000)]
    public int InvitationUsesPerMinute { get; set; } = 30;

    [Range(1, 1_000_000)]
    public int OperationsPerMinute { get; set; } = 60;
}
