using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;

namespace Murmli.Backend.Ai.Settings;

internal sealed partial class AiSettingsReader(
    IServiceScopeFactory scopeFactory,
    AiKeyProtector keyProtector,
    TimeProvider timeProvider,
    ILogger<AiSettingsReader> logger
)
{
    public static readonly TimeSpan CacheDuration = TimeSpan.FromMinutes(1);

    private volatile Snapshot? snapshot;

    // Throws if the database is disturbed: an expired snapshot could hold a removed key
    public async Task<AiSettings> GetAsync(CancellationToken cancellationToken = default)
    {
        if (snapshot is { } current && timeProvider.GetElapsedTime(current.Timestamp) < CacheDuration)
        {
            return current.Settings;
        }

        // Taken before the query: no key outlives the cache duration, whichever of several concurrent loads is stored last
        var timestamp = timeProvider.GetTimestamp();
        var settings = await ReadAsync(cancellationToken);
        snapshot = new Snapshot(settings, timestamp);
        return settings;
    }

    // Without the snapshot, for a test that must see a change just made
    public async Task<AiSettings> ReadAsync(CancellationToken cancellationToken = default)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        var models = await context
            .Set<AiActionModel>()
            .ToDictionaryAsync(entry => entry.ActionKind, entry => new AiModelChoice(entry.Provider, entry.Model), cancellationToken);
        var storedKeys = await context
            .Set<AiProviderKey>()
            .AsNoTracking()
            .Where(key => key.Provider == AiProviders.Anthropic)
            .OrderBy(key => key.Position)
            .ToListAsync(cancellationToken);
        var usableKeys = new List<UsableAiKey>();
        foreach (var key in storedKeys)
        {
            if (keyProtector.TryUnprotect(key.ProtectedKey, out var value))
            {
                usableKeys.Add(
                    new UsableAiKey
                    {
                        Id = key.Id,
                        Position = key.Position,
                        Value = value,
                    }
                );
            }
            else
            {
                LogKeyUnreadable(key.Position);
            }
        }

        return new AiSettings { Keys = usableKeys, Models = models };
    }

    private sealed class Snapshot(AiSettings settings, long timestamp)
    {
        public AiSettings Settings { get; } = settings;

        public long Timestamp { get; } = timestamp;
    }
}
