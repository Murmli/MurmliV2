using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Apps;

namespace Murmli.Backend.Api.Apps;

internal sealed partial class MinimumAppVersionReader(
    IServiceScopeFactory scopeFactory,
    TimeProvider timeProvider,
    ILogger<MinimumAppVersionReader> logger
)
{
    public static readonly TimeSpan CacheDuration = TimeSpan.FromMinutes(1);

    private static readonly TimeSpan FailureCacheDuration = TimeSpan.FromSeconds(10);

    // Also bounds how long a request waits: the load is shared, so none of them may cancel it
    private static readonly TimeSpan LoadTimeout = TimeSpan.FromSeconds(5);

    private readonly Lock loadLock = new();

    private Load? lastLoad;

    // Null while the minimum versions cannot be read
    public async Task<bool?> IsSupportedAsync(AppRelease release) =>
        await GetLoad().MinimumVersions is { } minimumVersions
            ? !(minimumVersions.TryGetValue(release.Platform.Key, out var minimumVersion) && release.Version.IsOlderThan(minimumVersion))
            : null;

    // One load for all waiting requests, so neither an anonymous caller nor a disturbance costs a query per request
    private Load GetLoad()
    {
        lock (loadLock)
        {
            if (lastLoad is null || IsExpired(lastLoad))
            {
                // Taken before the query: no value outlives the cache duration
                lastLoad = new Load(timeProvider.GetTimestamp(), LoadAsync());
            }

            return lastLoad;
        }
    }

    private bool IsExpired(Load load) =>
        load.MinimumVersions.IsCompletedSuccessfully
        && timeProvider.GetElapsedTime(load.Timestamp) >= (load.MinimumVersions.Result is null ? FailureCacheDuration : CacheDuration);

    private async Task<IReadOnlyDictionary<string, AppVersion>?> LoadAsync()
    {
        try
        {
            // A cancelled query ends only once the server answers or Npgsql gives up, so the wait has a limit of its own
            return await Task.Run(ReadAsync).WaitAsync(LoadTimeout, timeProvider);
        }
        catch (Exception exception)
        {
            LogMinimumVersionsUnreadable(exception);
            return null;
        }
    }

    private async Task<IReadOnlyDictionary<string, AppVersion>> ReadAsync()
    {
        using var timeout = new CancellationTokenSource(LoadTimeout, timeProvider);
        await using var scope = scopeFactory.CreateAsyncScope();
        return await scope
            .ServiceProvider.GetRequiredService<MurmliDbContext>()
            .Set<MinimumAppVersion>()
            .Where(minimum => minimum.Version != null)
            .ToDictionaryAsync(
                minimum => minimum.Platform,
                minimum => AppVersion.Find(minimum.Version) ?? throw new FormatException("A minimum version cannot be read."),
                timeout.Token
            );
    }

    private sealed record Load(long Timestamp, Task<IReadOnlyDictionary<string, AppVersion>?> MinimumVersions);
}
