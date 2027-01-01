using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Configuration;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Settings;

public sealed partial class BillingSettingsReader
{
    private readonly MurmliDbContext context;

    private readonly BillingSettingsCache cache;

    private readonly BillingDefaults defaults;

    private readonly ILogger<BillingSettingsReader> logger;

    internal BillingSettingsReader(
        MurmliDbContext context,
        BillingSettingsCache cache,
        BillingDefaults defaults,
        ILogger<BillingSettingsReader> logger
    )
    {
        this.context = context;
        this.cache = cache;
        this.defaults = defaults;
        this.logger = logger;
    }

    public async Task<T> GetAsync<T>(BillingSetting<T> setting, CancellationToken cancellationToken = default)
        where T : struct, IParsable<T>, IComparable<T>
    {
        var values = cache.Find() ?? await LoadAsync(cancellationToken);
        return setting.Parse(values[setting.Name]);
    }

    // Null for a setting per product without a default
    public async Task<T?> FindAsync<T>(BillingSetting<T> setting, CancellationToken cancellationToken = default)
        where T : struct, IParsable<T>, IComparable<T>
    {
        var values = cache.Find() ?? await LoadAsync(cancellationToken);
        return values.TryGetValue(setting.Name, out var value) ? setting.Parse(value) : null;
    }

    // Null for a setting without a default, which the admin area does not list either
    public BillingSettingKind? FindKind(string settingName) => defaults.Settings.SingleOrDefault(setting => setting.Name == settingName)?.Kind;

    private async Task<IReadOnlyDictionary<string, string>> LoadAsync(CancellationToken cancellationToken)
    {
        // Taken before the query: no value outlives the cache duration, whichever of several concurrent loads is stored last
        var timestamp = Stopwatch.GetTimestamp();
        // Over the caller's context: a second connection inside its transaction could wait forever for a free one in the pool
        var values = await context
            .Set<BillingSettingEntry>()
            .AsNoTracking()
            .ToDictionaryAsync(entry => entry.Name, entry => entry.Value, cancellationToken);
        foreach (var settingName in values.Keys.Where(settingName => !defaults.Contains(settingName)))
        {
            LogSettingWithoutDefault(settingName);
            values.Remove(settingName);
        }

        foreach (var setting in defaults.Settings)
        {
            if (!values.TryGetValue(setting.Name, out var value) || !setting.Accepts(value))
            {
                LogSettingInvalid(setting.Name);
                values[setting.Name] = defaults.Get(setting);
            }
        }

        cache.Store(values, timestamp);
        return values;
    }
}
