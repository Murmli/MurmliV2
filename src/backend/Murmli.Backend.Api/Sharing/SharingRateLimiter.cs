using System.Threading.RateLimiting;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Extensions;

namespace Murmli.Backend.Api.Sharing;

internal sealed class SharingRateLimiter : IDisposable
{
    private readonly PartitionedRateLimiter<Guid> invitations;

    private readonly PartitionedRateLimiter<Guid> invitationUses;

    private readonly PartitionedRateLimiter<Guid> operations;

    public SharingRateLimiter(IOptions<SharingOptions> options)
    {
        var rateLimits = options.Value.RateLimits;
        invitations = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<Guid>(rateLimits.InvitationsPerHour, TimeSpan.FromHours(1));
        invitationUses = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<Guid>(rateLimits.InvitationUsesPerMinute, TimeSpan.FromMinutes(1));
        operations = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<Guid>(rateLimits.OperationsPerMinute, TimeSpan.FromMinutes(1));
    }

    public bool TryAcquireInvitation(Guid accountId, out TimeSpan retryAfter) => invitations.TryAcquire(accountId, out retryAfter);

    public bool TryAcquireInvitationUse(Guid accountId, out TimeSpan retryAfter) => invitationUses.TryAcquire(accountId, out retryAfter);

    public bool TryAcquireOperation(Guid accountId, out TimeSpan retryAfter) => operations.TryAcquire(accountId, out retryAfter);

    public void Dispose()
    {
        invitations.Dispose();
        invitationUses.Dispose();
        operations.Dispose();
    }
}
