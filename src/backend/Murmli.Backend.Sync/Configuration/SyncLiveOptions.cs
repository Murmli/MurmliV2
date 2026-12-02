using System.ComponentModel.DataAnnotations;

namespace Murmli.Backend.Sync.Configuration;

public sealed class SyncLiveOptions
{
    [Range(1, 120)]
    public int HeartbeatSeconds { get; set; } = 25;

    [Range(typeof(TimeSpan), "00:00:00.100", "00:29:00")]
    public TimeSpan MaxDuration { get; set; } = TimeSpan.FromMinutes(20);

    [Range(typeof(TimeSpan), "00:00:00", "00:29:00")]
    public TimeSpan MaxDurationSpread { get; set; } = TimeSpan.FromMinutes(5);

    [Range(0, 3_600)]
    public int ShutdownReconnectWindowSeconds { get; set; } = 60;

    [Range(1, 3_600)]
    public int UnannouncedReconnectWindowSeconds { get; set; } = 5;

    [Range(1, 1_000)]
    public int MaxConnectionsPerAccount { get; set; } = 3;

    [Range(typeof(TimeSpan), "00:00:01", "01:00:00")]
    public TimeSpan ConnectionLimitRetryAfter { get; set; } = TimeSpan.FromMinutes(5);

    [Range(typeof(TimeSpan), "00:00:00.100", "00:10:00")]
    public TimeSpan SelfCheckInterval { get; set; } = TimeSpan.FromSeconds(30);

    [Range(typeof(TimeSpan), "00:00:00.100", "00:01:00")]
    public TimeSpan SelfCheckTimeout { get; set; } = TimeSpan.FromSeconds(10);

    [Range(typeof(TimeSpan), "00:00:00", "00:00:10")]
    public TimeSpan NudgeCoalescingWindow { get; set; } = TimeSpan.FromMilliseconds(500);
}
