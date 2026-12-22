using System.Threading.RateLimiting;
using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Subscriptions;

internal sealed class PurchaseReportRateLimiter(IOptions<PurchaseReportOptions> options) : IDisposable
{
    private readonly PartitionedRateLimiter<Guid> reports = PartitionedRateLimiter.Create<Guid, Guid>(accountId =>
        RateLimitPartition.GetFixedWindowLimiter(
            accountId,
            _ => new FixedWindowRateLimiterOptions { PermitLimit = options.Value.PerAccountPerMinute, Window = TimeSpan.FromMinutes(1) }
        )
    );

    public bool TryAcquire(Guid accountId, out TimeSpan retryAfter)
    {
        using var lease = reports.AttemptAcquire(accountId);
        retryAfter = lease.TryGetMetadata(MetadataName.RetryAfter, out var leaseRetryAfter) ? leaseRetryAfter : TimeSpan.Zero;
        return lease.IsAcquired;
    }

    public void Dispose() => reports.Dispose();
}
