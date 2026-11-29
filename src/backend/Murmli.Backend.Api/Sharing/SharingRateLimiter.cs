using System.Threading.RateLimiting;
using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Sharing;

internal sealed class SharingRateLimiter : IDisposable
{
    private readonly PartitionedRateLimiter<Guid> invitations;

    private readonly PartitionedRateLimiter<Guid> invitationUses;

    private readonly PartitionedRateLimiter<Guid> operations;

    public SharingRateLimiter(IOptions<SharingOptions> options)
    {
        var rateLimits = options.Value.RateLimits;
        invitations = CreateFixedWindowLimiter(rateLimits.InvitationsPerHour, TimeSpan.FromHours(1));
        invitationUses = CreateFixedWindowLimiter(rateLimits.InvitationUsesPerMinute, TimeSpan.FromMinutes(1));
        operations = CreateFixedWindowLimiter(rateLimits.OperationsPerMinute, TimeSpan.FromMinutes(1));
    }

    public bool TryAcquireInvitation(Guid accountId, out TimeSpan retryAfter) => TryAcquire(invitations, accountId, out retryAfter);

    public bool TryAcquireInvitationUse(Guid accountId, out TimeSpan retryAfter) => TryAcquire(invitationUses, accountId, out retryAfter);

    public bool TryAcquireOperation(Guid accountId, out TimeSpan retryAfter) => TryAcquire(operations, accountId, out retryAfter);

    public void Dispose()
    {
        invitations.Dispose();
        invitationUses.Dispose();
        operations.Dispose();
    }

    private static PartitionedRateLimiter<Guid> CreateFixedWindowLimiter(int permitLimit, TimeSpan window)
    {
        var windowOptions = new FixedWindowRateLimiterOptions { PermitLimit = permitLimit, Window = window };
        return PartitionedRateLimiter.Create<Guid, Guid>(accountId => RateLimitPartition.GetFixedWindowLimiter(accountId, _ => windowOptions));
    }

    private static bool TryAcquire(PartitionedRateLimiter<Guid> limiter, Guid accountId, out TimeSpan retryAfter)
    {
        using var lease = limiter.AttemptAcquire(accountId);
        retryAfter = lease.TryGetMetadata(MetadataName.RetryAfter, out var leaseRetryAfter) ? leaseRetryAfter : TimeSpan.Zero;
        return lease.IsAcquired;
    }
}
