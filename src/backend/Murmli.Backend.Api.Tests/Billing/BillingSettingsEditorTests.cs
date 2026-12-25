using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Settings;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Billing;

public class BillingSettingsEditorTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string StartingCreditsName = "StartingCredits";

    private const string InvalidValue = "many";

    private static readonly TimeSpan PollInterval = TimeSpan.FromMilliseconds(50);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangeAsync_ValueHeldInCache_AppliesOnceTheStatedTimeHasPassed()
    {
        await using var api = await StartApiAsync(("Billing:SettingsCacheDuration", "00:00:01"));
        var accountId = await SignInAsync(api);
        Assert.Equal(4711, await ReadStartingCreditsAsync(api));
        await AssertStoredAsync(api, "4712", "4711", accountId);
        var changedAt = Stopwatch.GetTimestamp();
        TimeSpan appliesWithin;
        await using (var scope = api.Services.CreateAsyncScope())
        {
            appliesWithin = scope.ServiceProvider.GetRequiredService<BillingSettingsEditor>().AppliesWithin;
        }

        int startingCredits;
        bool hasStatedTimePassed;
        do
        {
            await Task.Delay(PollInterval, TestContext.Current.CancellationToken);
            hasStatedTimePassed = Stopwatch.GetElapsedTime(changedAt) >= appliesWithin;
            startingCredits = await ReadStartingCreditsAsync(api);
        } while (startingCredits == 4711 && !hasStatedTimePassed);

        Assert.Equal(TimeSpan.FromSeconds(1), appliesWithin);
        Assert.Equal(4712, startingCredits);
    }

    [Theory]
    [InlineData(StartingCreditsName, "4711", " 5 ", "5")]
    [InlineData(StartingCreditsName, "4711", "+5", "5")]
    [InlineData("SubscriptionShareable.prodtest", "false", "TRUE", "true")]
    [InlineData("RenewalTolerance", "01:30:00", "7", "7.00:00:00")]
    [InlineData("RenewalTolerance", "01:30:00", "1:2:3", "01:02:03")]
    public async Task ChangeAsync_OtherSpellingOfValue_StoresAndRecordsCanonicalText(string name, string oldValue, string value, string expected)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);
        await Administration.ChangeBillingSettingAsync(name, oldValue);

        var result = await ChangeAsync(api, name, value, oldValue, accountId);

        Assert.Equal(BillingSettingChangeStatus.Stored, result.Status);
        Assert.Equal((expected, expected), (result.State?.Value, result.State?.StoredValue));
        Assert.Equal(expected, await BillingSettingQueries.FindValueAsync(api, name));
        var change = Assert.Single(await BillingSettingQueries.ReadChangesAsync(api));
        Assert.Equal((oldValue, expected), (change.OldValue, change.NewValue));
    }

    [Theory]
    [InlineData(StartingCreditsName, "4711", "4711")]
    [InlineData(StartingCreditsName, "4711", "+4711")]
    [InlineData("SubscriptionShareable.prodtest", "true", "TRUE")]
    public async Task ChangeAsync_ValueAlreadyStored_SucceedsWithoutRecord(string name, string storedValue, string value)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);

        var result = await ChangeAsync(api, name, value, storedValue, accountId);

        Assert.Equal((BillingSettingChangeStatus.Stored, storedValue), (result.Status, result.State?.Value));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
    }

    [Theory]
    [InlineData("4711", "4710")]
    [InlineData("4711", null)]
    [InlineData("4711", " 4711")]
    [InlineData(InvalidValue, "4711")]
    [InlineData(InvalidValue, null)]
    [InlineData(null, "4711")]
    public async Task ChangeAsync_OtherValueExpected_ChangesNothing(string? storedValue, string? expectedValue)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);
        await StoreStartingCreditsAsync(storedValue);

        // The value already stored included: the person decided on another one
        foreach (var value in new[] { "4711", "4712" })
        {
            var result = await ChangeAsync(api, StartingCreditsName, value, expectedValue, accountId);
            Assert.Equal(new BillingSettingChangeResult(BillingSettingChangeStatus.Conflict), result);
        }

        Assert.Equal(storedValue, await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
    }

    [Theory]
    [InlineData(null)]
    [InlineData(InvalidValue)]
    [InlineData("1000001")]
    public async Task ChangeAsync_EntryMissingOrInvalid_StoresValueAndRecordsFormerText(string? storedValue)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);
        await StoreStartingCreditsAsync(storedValue);

        // The default applies already, but only as long as the entry stays invalid
        await AssertStoredAsync(api, "4711", storedValue, accountId);

        Assert.Equal("4711", await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        var change = Assert.Single(await BillingSettingQueries.ReadChangesAsync(api));
        Assert.Equal((storedValue, "4711"), (change.OldValue, change.NewValue));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAsync_TwoConcurrentChanges_StoresAndRecordsOnlyOne(bool entryExists)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);
        var storedValue = entryExists ? "4711" : null;
        await StoreStartingCreditsAsync(storedValue);
        Task<BillingSettingChangeResult>[] changes;
        // Both have read the entry, wait for this write and continue at once when it rolls back
        await using (await BeginManualWriteAsync(entryExists, "1"))
        {
            changes =
            [
                ChangeAsync(api, StartingCreditsName, "4712", storedValue, accountId),
                ChangeAsync(api, StartingCreditsName, "4713", storedValue, accountId),
            ];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        var results = await Task.WhenAll(changes);

        Assert.Single(results, result => result.Status == BillingSettingChangeStatus.Conflict);
        var winner = Assert.Single(results, result => result.Status == BillingSettingChangeStatus.Stored);
        Assert.Equal(winner.State?.StoredValue, await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        var change = Assert.Single(await BillingSettingQueries.ReadChangesAsync(api));
        Assert.Equal((storedValue, winner.State?.StoredValue), (change.OldValue, change.NewValue));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAsync_EntryWrittenBySqlAfterTheRead_KeepsIt(bool entryExists)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);
        var storedValue = entryExists ? "4711" : null;
        await StoreStartingCreditsAsync(storedValue);
        await using var manualWrite = await BeginManualWriteAsync(entryExists, "4713");
        var change = ChangeAsync(api, StartingCreditsName, "4712", storedValue, accountId);
        await Administration.WaitForLockWaitersAsync(1);

        await manualWrite.CommitAsync();

        Assert.Equal(BillingSettingChangeStatus.Conflict, (await change).Status);
        Assert.Equal("4713", await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
    }

    [Theory]
    [InlineData("billing.settings", true)]
    [InlineData("billing.settings", false)]
    [InlineData("billing.setting_changes", true)]
    [InlineData("billing.setting_changes", false)]
    public async Task ChangeAsync_OneOfTheWritesFails_LeavesNeitherValueNorRecord(string failingTable, bool entryExists)
    {
        await using var api = await StartApiAsync();
        var accountId = await SignInAsync(api);
        var storedValue = entryExists ? "4711" : null;
        await StoreStartingCreditsAsync(storedValue);
        await Administration.FailWritesAsync(failingTable, "INSERT OR UPDATE", "true", PostgresErrorCodes.RaiseException);

        await Assert.ThrowsAsync<DbUpdateException>(() => ChangeAsync(api, StartingCreditsName, "4712", storedValue, accountId));

        Assert.Equal(storedValue, await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
        await Administration.StopFailingWritesAsync();
        await AssertStoredAsync(api, "4712", storedValue, accountId);
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    [InlineData(false, false)]
    public async Task ChangeAsync_AnswerOfTheCommitIsLost_StoresAndRecordsOnce(bool reachesDatabase, bool entryExists)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits, ("Database:MaxRetryDelay", "00:00:00.010"));
        var accountId = await SignInAsync(api);
        var storedValue = entryExists ? "4711" : null;
        await StoreStartingCreditsAsync(storedValue);
        commits.CommitsUntilLoss = 1;

        await AssertStoredAsync(api, "4712", storedValue, accountId);

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal("4712", await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        var change = Assert.Single(await BillingSettingQueries.ReadChangesAsync(api));
        Assert.Equal((storedValue, "4712"), (change.OldValue, change.NewValue));
    }

    private Task<ApiHost> StartApiAsync(params (string Key, string Value)[] configuration) => StartApiAsync(interceptor: null, configuration);

    private Task<ApiHost> StartApiAsync(IInterceptor? interceptor, params (string Key, string Value)[] configuration) =>
        ApiHost.StartAsync(
            connectionString,
            configuration.ToDictionary(entry => entry.Key, string? (entry) => entry.Value),
            interceptor: interceptor
        );

    private static async Task<Guid> SignInAsync(ApiHost api) => (await SyncTestDevice.SignInAsync(api, firstSync: false)).AccountId;

    private Task StoreStartingCreditsAsync(string? value) =>
        value is null
            ? Administration.RemoveBillingSettingAsync(StartingCreditsName)
            : Administration.ChangeBillingSettingAsync(StartingCreditsName, value);

    private Task<HeldTransaction> BeginManualWriteAsync(bool entryExists, string value) =>
        entryExists
            ? Administration.BeginBillingSettingChangeAsync(StartingCreditsName, value)
            : Administration.BeginBillingSettingInsertAsync(StartingCreditsName, value);

    private static async Task AssertStoredAsync(ApiHost api, string value, string? expectedValue, Guid accountId) =>
        Assert.Equal(BillingSettingChangeStatus.Stored, (await ChangeAsync(api, StartingCreditsName, value, expectedValue, accountId)).Status);

    private static async Task<BillingSettingChangeResult> ChangeAsync(
        ApiHost api,
        string name,
        string value,
        string? expectedValue,
        Guid accountId
    )
    {
        await using var scope = api.Services.CreateAsyncScope();
        return await scope
            .ServiceProvider.GetRequiredService<BillingSettingsEditor>()
            .ChangeAsync(name, value, expectedValue, accountId, TestContext.Current.CancellationToken);
    }

    private static async Task<int> ReadStartingCreditsAsync(ApiHost api)
    {
        await using var scope = api.Services.CreateAsyncScope();
        return await scope
            .ServiceProvider.GetRequiredService<BillingSettingsReader>()
            .GetAsync(BillingSettings.StartingCredits, TestContext.Current.CancellationToken);
    }
}
