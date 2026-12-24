using System.Threading.RateLimiting;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Extensions;

namespace Murmli.Backend.Api.Subscriptions;

internal sealed class PurchaseReportRateLimiter(IOptions<PurchaseReportOptions> options) : IDisposable
{
    private readonly PartitionedRateLimiter<Guid> reports = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<Guid>(
        options.Value.PerAccountPerMinute,
        TimeSpan.FromMinutes(1)
    );

    public bool TryAcquire(Guid accountId, out TimeSpan retryAfter) => reports.TryAcquire(accountId, out retryAfter);

    public void Dispose() => reports.Dispose();
}
