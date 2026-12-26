using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Configuration;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Npgsql;

namespace Murmli.Backend.Billing.Settings;

// Works on the table instead of the values BillingSettingsReader holds, which may be older than a change just made
public sealed class BillingSettingsEditor
{
    private readonly MurmliDbContext context;

    private readonly BillingDefaults defaults;

    private readonly TimeProvider timeProvider;

    internal BillingSettingsEditor(
        MurmliDbContext context,
        BillingDefaults defaults,
        TimeProvider timeProvider,
        IOptions<BillingOptions> options
    )
    {
        this.context = context;
        this.defaults = defaults;
        this.timeProvider = timeProvider;
        AppliesWithin = options.Value.SettingsCacheDuration;
        // The overload for a TimeSpan turns less than half a second into 0, which means no limit
        context.Database.SetCommandTimeout((int)Math.Ceiling(options.Value.LockTimeout.TotalSeconds));
    }

    // Every instance reads the table again after this time at the latest
    public TimeSpan AppliesWithin { get; }

    public async Task<IReadOnlyList<BillingSettingState>> GetAllAsync(CancellationToken cancellationToken = default)
    {
        var storedValues = await context
            .Set<BillingSettingEntry>()
            .AsNoTracking()
            .ToDictionaryAsync(entry => entry.Name, entry => entry.Value, cancellationToken);
        return [.. defaults.Settings.Select(setting => Describe(setting, storedValues.GetValueOrDefault(setting.Name)))];
    }

    // Null for an unknown setting
    public async Task<IReadOnlyList<BillingSettingChangeEntry>?> FindChangesAsync(
        string settingName,
        CancellationToken cancellationToken = default
    ) =>
        Find(settingName) is null
            ? null
            : await context
                .Set<BillingSettingChange>()
                .Where(change => change.SettingName == settingName)
                .OrderByDescending(change => change.ChangedAt)
                .ThenByDescending(change => change.Id)
                .LeftJoin(
                    context.Users,
                    change => change.AccountId,
                    user => user.Id,
                    (change, user) =>
                        new BillingSettingChangeEntry(change.OldValue, change.NewValue, change.ChangedAt, user == null ? null : user.DisplayName)
                )
                .ToListAsync(cancellationToken);

    // The expected value is the stored text the person saw, null for a missing row
    public async Task<BillingSettingChangeResult> ChangeAsync(
        string settingName,
        string value,
        string? expectedValue,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        if (Find(settingName) is not { } setting)
        {
            return new BillingSettingChangeResult(BillingSettingChangeStatus.SettingNotFound);
        }

        if (!setting.Accepts(value))
        {
            return new BillingSettingChangeResult(BillingSettingChangeStatus.ValueInvalid);
        }

        var entry = await context.Set<BillingSettingEntry>().SingleOrDefaultAsync(stored => stored.Name == settingName, cancellationToken);
        if (entry?.Value != expectedValue)
        {
            return new BillingSettingChangeResult(BillingSettingChangeStatus.Conflict);
        }

        var newValue = setting.Normalize(value);
        var status =
            entry?.Value == newValue
                ? BillingSettingChangeStatus.Stored
                : await StoreAsync(entry, settingName, newValue, accountId, cancellationToken);
        return new BillingSettingChangeResult(status, status == BillingSettingChangeStatus.Stored ? Describe(setting, newValue) : null);
    }

    private async Task<BillingSettingChangeStatus> StoreAsync(
        BillingSettingEntry? entry,
        string settingName,
        string newValue,
        Guid accountId,
        CancellationToken cancellationToken
    )
    {
        var change = new BillingSettingChange
        {
            Id = Guid.NewGuid(),
            SettingName = settingName,
            AccountId = accountId,
            ChangedAt = timeProvider.GetUtcNow(),
            OldValue = entry?.Value,
            NewValue = newValue,
        };
        context.Add(change);
        if (entry is null)
        {
            context.Add(new BillingSettingEntry { Name = settingName, Value = newValue });
        }
        else
        {
            entry.Value = newValue;
        }

        try
        {
            await context.SaveChangesAsync(cancellationToken);
            return BillingSettingChangeStatus.Stored;
        }
        // Another change of the entry came first, or this is the replay of a commit whose answer was lost: only then the own change exists
        catch (DbUpdateException exception)
            when (exception is DbUpdateConcurrencyException
                || exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation }
            )
        {
            context.ChangeTracker.Clear();
            return await context.Set<BillingSettingChange>().AnyAsync(stored => stored.Id == change.Id, cancellationToken)
                ? BillingSettingChangeStatus.Stored
                : BillingSettingChangeStatus.Conflict;
        }
        // Only the account of the change is a foreign key here
        catch (DbUpdateException exception) when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.ForeignKeyViolation })
        {
            context.ChangeTracker.Clear();
            return BillingSettingChangeStatus.AccountGone;
        }
    }

    private BillingSetting? Find(string settingName) => defaults.Settings.SingleOrDefault(setting => setting.Name == settingName);

    private BillingSettingState Describe(BillingSetting setting, string? storedValue)
    {
        var validValue = storedValue is not null && setting.Accepts(storedValue) ? storedValue : null;
        return new BillingSettingState(
            setting.Name,
            setting.Kind,
            setting.MinimumText,
            setting.MaximumText,
            setting.Normalize(validValue ?? defaults.Get(setting)),
            storedValue,
            validValue is not null
        );
    }
}
