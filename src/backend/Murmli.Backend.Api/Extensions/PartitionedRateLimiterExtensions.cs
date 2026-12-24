using System.Threading.RateLimiting;

namespace Murmli.Backend.Api.Extensions;

internal static class PartitionedRateLimiterExtensions
{
    public static PartitionedRateLimiter<TKey> CreateFixedWindowLimiter<TKey>(int permitLimit, TimeSpan window)
        where TKey : notnull
    {
        var options = new FixedWindowRateLimiterOptions { PermitLimit = permitLimit, Window = window };
        return PartitionedRateLimiter.Create<TKey, TKey>(key => RateLimitPartition.GetFixedWindowLimiter(key, _ => options));
    }

    public static bool TryAcquire<TKey>(this PartitionedRateLimiter<TKey> limiter, TKey key, out TimeSpan retryAfter, int permitCount = 1)
    {
        using var lease = limiter.AttemptAcquire(key, permitCount);
        retryAfter = lease.TryGetMetadata(MetadataName.RetryAfter, out var leaseRetryAfter) ? leaseRetryAfter : TimeSpan.Zero;
        return lease.IsAcquired;
    }
}
