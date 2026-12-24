using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Billing;

public class BillingSettingsSeederTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string StartingCreditsName = "StartingCredits";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData("""{"StartingCredits":4712}""")]
    [InlineData("""{"StartingCredits":"4712"}""")]
    [InlineData("""{"StartingCredits":4712,"FutureNumber":1.5,"FutureSwitch":true}""")]
    public async Task StartingAsync_EntryMissing_CreatesOnlyKnownSettingWithDefault(string defaults)
    {
        await using var api = await StartApiAsync(defaults);

        var entries = await ReadEntriesAsync(api);
        Assert.Equal("4712", entries[StartingCreditsName]);
        Assert.DoesNotContain("FutureNumber", entries.Keys);
        Assert.DoesNotContain("FutureSwitch", entries.Keys);
    }

    [Fact]
    public async Task StartingAsync_DefaultsNameProducts_CreatesTheirEntriesAndKeepsExistingOnes()
    {
        await (await StartApiAsync("""{"SubscriptionQuota.prodA":5,"SubscriptionShareable.prodA":true}""")).DisposeAsync();

        await using var api = await StartApiAsync(
            """{"SubscriptionQuota.prodA":6,"SubscriptionQuota.prodB":"7","SubscriptionShareable.prodB":false,"Subscriptionquota.prodC":8}"""
        );

        var entries = await ReadEntriesAsync(api);
        Assert.Equal(("5", "7"), (entries["SubscriptionQuota.prodA"], entries["SubscriptionQuota.prodB"]));
        Assert.Equal(("true", "false"), (entries["SubscriptionShareable.prodA"], entries["SubscriptionShareable.prodB"]));
        Assert.DoesNotContain("Subscriptionquota.prodC", entries.Keys);
    }

    [Fact]
    public async Task StartingAsync_InstancesStartingConcurrently_CreateOneEntry()
    {
        await using var api = await StartApiAsync("{}");
        var administration = new DatabaseAdministration(connectionString);
        await administration.RemoveBillingSettingAsync(StartingCreditsName);
        Task[] starts;
        // All instances wait for this insert and continue at once when it rolls back
        await using (await administration.BeginBillingSettingInsertAsync(StartingCreditsName, "4713"))
        {
            starts = [.. Enumerable.Range(0, 4).Select(async _ => await (await StartApiAsync("""{"StartingCredits":4712}""")).DisposeAsync())];
            await administration.WaitForLockWaitersAsync(starts.Length);
        }

        await Task.WhenAll(starts);

        Assert.Equal("4712", (await ReadEntriesAsync(api))[StartingCreditsName]);
    }

    [Fact]
    public async Task StartingAsync_EntryExistsAndDefaultChanged_KeepsEntry()
    {
        await using (await StartApiAsync("""{"StartingCredits":4712}"""))
        {
            await new DatabaseAdministration(connectionString).ChangeBillingSettingAsync(StartingCreditsName, "4713");
        }

        await using var api = await StartApiAsync("""{"StartingCredits":4714}""");

        Assert.Equal("4713", (await ReadEntriesAsync(api))[StartingCreditsName]);
    }

    [Fact]
    public async Task StartingAsync_ChangeOfEntryNotCommittedYet_StartsWithoutWaitingForIt()
    {
        await (await StartApiAsync("""{"StartingCredits":4712}""")).DisposeAsync();
        await using var change = await new DatabaseAdministration(connectionString).BeginBillingSettingChangeAsync(StartingCreditsName, "4713");
        // The short timeout lets a start that waits for the change fail quickly
        await using var api = await ApiHost.StartAsync(connectionString + ";Command Timeout=3");

        Assert.Equal("4712", (await ReadEntriesAsync(api))[StartingCreditsName]);
        await change.CommitAsync();
        Assert.Equal("4713", (await ReadEntriesAsync(api))[StartingCreditsName]);
    }

    private Task<ApiHost> StartApiAsync(string defaults) =>
        ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Billing:Defaults"] = BillingDefaultsJson.With(defaults) });

    private static Task<Dictionary<string, string>> ReadEntriesAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context
                .Set<BillingSettingEntry>()
                .AsNoTracking()
                .ToDictionaryAsync(entry => entry.Name, entry => entry.Value, TestContext.Current.CancellationToken)
        );
}
