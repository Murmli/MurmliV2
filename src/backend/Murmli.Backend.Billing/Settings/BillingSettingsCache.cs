using System.Diagnostics;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Configuration;

namespace Murmli.Backend.Billing.Settings;

internal sealed class BillingSettingsCache(IOptions<BillingOptions> options)
{
    private readonly TimeSpan duration = options.Value.SettingsCacheDuration;

    private volatile Snapshot? snapshot;

    public IReadOnlyDictionary<string, string>? Find() =>
        snapshot is { } current && Stopwatch.GetElapsedTime(current.Timestamp) < duration ? current.Values : null;

    public void Store(IReadOnlyDictionary<string, string> values, long timestamp) => snapshot = new Snapshot(values, timestamp);

    private sealed record Snapshot(IReadOnlyDictionary<string, string> Values, long Timestamp);
}
