using System.Diagnostics.CodeAnalysis;
using System.Threading.RateLimiting;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.Sync;

internal sealed class SyncRateLimiter : IDisposable
{
    private static readonly TimeSpan Minute = TimeSpan.FromMinutes(1);

    // Keyed by a string: devices choose their ids and the Guid hash has no seed, while Dictionary switches string keys to randomized hashing on collisions
    private readonly PartitionedRateLimiter<string> deviceRequests;

    private readonly PartitionedRateLimiter<Guid> accountRequests;

    private readonly PartitionedRateLimiter<Guid> accountCommands;

    private readonly PartitionedRateLimiter<string> deviceLiveConnects;

    public SyncRateLimiter(IOptions<SyncOptions> options)
    {
        var rateLimits = options.Value.RateLimits;
        deviceRequests = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<string>(rateLimits.DeviceRequestsPerMinute, Minute);
        accountRequests = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<Guid>(rateLimits.AccountRequestsPerMinute, Minute);
        deviceLiveConnects = PartitionedRateLimiterExtensions.CreateFixedWindowLimiter<string>(rateLimits.LiveConnectsPerDevicePerMinute, Minute);
        var commandBucket = new TokenBucketRateLimiterOptions
        {
            TokenLimit = rateLimits.AccountCommandsPerHour,
            ReplenishmentPeriod = Minute,
            TokensPerPeriod = Math.Max(1, rateLimits.AccountCommandsPerHour / 60),
        };
        accountCommands = PartitionedRateLimiter.Create<Guid, Guid>(accountId =>
            RateLimitPartition.GetTokenBucketLimiter(accountId, _ => commandBucket)
        );
    }

    public bool TryAcquireRequest(Guid accountId, Guid deviceId, out TimeSpan retryAfter, [NotNullWhen(false)] out string? rejection)
    {
        rejection =
            !accountRequests.TryAcquire(accountId, out retryAfter, permitCount: 0) ? SyncRequestRejection.RateLimitedAccount
            : !deviceRequests.TryAcquire($"{accountId:N}{deviceId:N}", out retryAfter) ? SyncRequestRejection.RateLimitedDevice
            : !accountRequests.TryAcquire(accountId, out retryAfter) ? SyncRequestRejection.RateLimitedAccount
            : null;
        return rejection is null;
    }

    public bool TryAcquireCommands(Guid accountId, int commandCount, out TimeSpan retryAfter) =>
        accountCommands.TryAcquire(accountId, out retryAfter, commandCount);

    public bool TryAcquireLiveConnection(Guid accountId, Guid deviceId, out TimeSpan retryAfter) =>
        deviceLiveConnects.TryAcquire($"{accountId:N}{deviceId:N}", out retryAfter);

    public void Dispose()
    {
        deviceRequests.Dispose();
        accountRequests.Dispose();
        accountCommands.Dispose();
        deviceLiveConnects.Dispose();
    }
}
