using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Billing;

public class BillingSettingsReaderTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const int DefaultStartingCredits = 4712;

    private const string InvalidEvent = "BillingSettingInvalid";

    private const string WithoutDefaultEvent = "BillingSettingWithoutDefault";

    private static readonly TimeSpan PollInterval = TimeSpan.FromMilliseconds(50);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private readonly List<LogRecord> logRecords = [];

    [Fact]
    public async Task GetAsync_EntryChanged_ReturnsNewValueOnceCacheDurationHasPassed()
    {
        await using var api = await StartApiAsync(("Billing:SettingsCacheDuration", "00:00:01"));
        Assert.Equal(DefaultStartingCredits, await ReadStartingCreditsAsync(api));
        await ChangeStartingCreditsAsync("4713");
        var changedAt = Stopwatch.GetTimestamp();

        int startingCredits;
        bool cacheDurationPassed;
        do
        {
            await Task.Delay(PollInterval, TestContext.Current.CancellationToken);
            cacheDurationPassed = Stopwatch.GetElapsedTime(changedAt) >= TimeSpan.FromSeconds(1);
            startingCredits = await ReadStartingCreditsAsync(api);
        } while (startingCredits == DefaultStartingCredits && !cacheDurationPassed);

        Assert.Equal(4713, startingCredits);
    }

    [Fact]
    public async Task GetAsync_EntryChangedWithinCacheDuration_ReturnsHeldValue()
    {
        await using var api = await StartApiAsync(("Billing:SettingsCacheDuration", "00:10:00"));
        await ReadStartingCreditsAsync(api);
        await ChangeStartingCreditsAsync("4713");

        Assert.Equal(DefaultStartingCredits, await ReadStartingCreditsAsync(api));
    }

    [Fact]
    public async Task GetAsync_LoadTookLongerThanCacheDuration_ReturnsNewValueOnNextRead()
    {
        await using var api = await StartApiAsync(("Billing:SettingsCacheDuration", "00:00:01"));
        var administration = new DatabaseAdministration(connectionString);
        Task<int> slowRead;
        await using (await administration.LockBillingSettingsTableAsync())
        {
            slowRead = ReadStartingCreditsAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            await Task.Delay(TimeSpan.FromMilliseconds(1100), TestContext.Current.CancellationToken);
        }

        Assert.Equal(DefaultStartingCredits, await slowRead);
        await ChangeStartingCreditsAsync("4713");

        Assert.Equal(4713, await ReadStartingCreditsAsync(api));
    }

    [Theory]
    [InlineData("0", 0)]
    [InlineData("1000000", 1_000_000)]
    public async Task GetAsync_EntryAtLimitOfRange_ReturnsEntry(string value, int expected)
    {
        await using (var api = await StartApiAsync())
        {
            await ChangeStartingCreditsAsync(value);

            Assert.Equal(expected, await ReadStartingCreditsAsync(api));
        }

        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name is InvalidEvent or WithoutDefaultEvent);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("many918273645")]
    [InlineData("1.5")]
    [InlineData("-1")]
    [InlineData("1000001")]
    [InlineData("918273645918273645")]
    public async Task GetAsync_EntryMissingOrInvalid_ReturnsDefaultAndLogsSettingName(string? value)
    {
        await using (var api = await StartApiAsync())
        {
            await (
                value is null
                    ? new DatabaseAdministration(connectionString).RemoveBillingSettingAsync(BillingSettings.StartingCredits.Name)
                    : ChangeStartingCreditsAsync(value)
            );

            Assert.Equal(DefaultStartingCredits, await ReadStartingCreditsAsync(api));
        }

        AssertLoggedOnce(InvalidEvent, "StartingCredits");
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == WithoutDefaultEvent);
        Assert.All(logRecords, logRecord => Assert.DoesNotContain("918273645", TestTelemetry.Describe(logRecord)));
    }

    [Fact]
    public async Task GetAsync_EntryWithoutDefault_IgnoresItAndLogsSettingName()
    {
        await using (var api = await StartApiAsync())
        {
            await new DatabaseAdministration(connectionString).AddBillingSettingAsync("UnknownSetting", "918273645");

            Assert.Equal(DefaultStartingCredits, await ReadStartingCreditsAsync(api));
        }

        AssertLoggedOnce(WithoutDefaultEvent, "UnknownSetting");
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == InvalidEvent);
        Assert.All(logRecords, logRecord => Assert.DoesNotContain("918273645", TestTelemetry.Describe(logRecord)));
    }

    [Fact]
    public async Task GetAsync_InsideTransactionWithSinglePooledConnection_ReadsOverTheCallersConnection()
    {
        await using var api = await StartApiAsync(("Database:MaxPoolSize", "1"));
        await using var scope = api.Services.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        var reader = scope.ServiceProvider.GetRequiredService<BillingSettingsReader>();

        var startingCredits = await context
            .Database.CreateExecutionStrategy()
            .ExecuteAsync(
                async cancellationToken =>
                {
                    await using var transaction = await context.Database.BeginTransactionAsync(cancellationToken);
                    return await reader.GetAsync(BillingSettings.StartingCredits, cancellationToken);
                },
                TestContext.Current.CancellationToken
            );

        Assert.Equal(DefaultStartingCredits, startingCredits);
    }

    private Task<ApiHost> StartApiAsync(params (string Key, string Value)[] configuration)
    {
        var additionalConfiguration = configuration.ToDictionary(entry => entry.Key, string? (entry) => entry.Value);
        additionalConfiguration["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{DefaultStartingCredits}}}""");
        return ApiHost.StartAsync(connectionString, additionalConfiguration, logRecords: logRecords);
    }

    private Task ChangeStartingCreditsAsync(string value) =>
        new DatabaseAdministration(connectionString).ChangeBillingSettingAsync(BillingSettings.StartingCredits.Name, value);

    private static async Task<int> ReadStartingCreditsAsync(ApiHost api)
    {
        await using var scope = api.Services.CreateAsyncScope();
        return await scope
            .ServiceProvider.GetRequiredService<BillingSettingsReader>()
            .GetAsync(BillingSettings.StartingCredits, TestContext.Current.CancellationToken);
    }

    private void AssertLoggedOnce(string eventName, string settingName)
    {
        var logRecord = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == eventName);
        Assert.Equal(LogLevel.Error, logRecord.LogLevel);
        Assert.Equal(settingName, logRecord.Attributes!.ToDictionary()["SettingName"]);
    }
}
