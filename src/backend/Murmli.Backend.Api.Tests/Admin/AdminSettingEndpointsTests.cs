using System.Net;
using System.Text;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminSettingEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string StartingCreditsName = "StartingCredits";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task GetSettings_ValidEntries_DescribesEverySettingWithKindRangeAndValue()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        var settings = (await admin.ReadSettingsAsync()).Settings;

        Assert.Equal(
            JsonNode.Parse(ApiHost.BillingDefaults)!.AsObject().Select(setting => setting.Key).Order(StringComparer.Ordinal),
            settings.Select(setting => setting.Name).Order(StringComparer.Ordinal)
        );
        Assert.All(settings, setting => Assert.True(setting.IsValid));
        AdminSettingResponse[] settingsOfEachKind =
        [
            new(StartingCreditsName, "integer", "0", "1000000", "4711", "4711", IsValid: true),
            new("RenewalTolerance", "duration", "00:00:00", "7.00:00:00", "01:30:00", "01:30:00", IsValid: true),
            new("SubscriptionQuota.prodtest", "integer", "1", "1000000", "50", "50", IsValid: true),
            new("SubscriptionShareable.prodtest", "boolean", "false", "true", "true", "true", IsValid: true),
        ];
        Assert.All(settingsOfEachKind, setting => Assert.Contains(setting, settings));
    }

    [Theory]
    [InlineData(StartingCreditsName, null, "4711")]
    [InlineData(StartingCreditsName, "many", "4711")]
    [InlineData(StartingCreditsName, "1000001", "4711")]
    [InlineData("SubscriptionShareable.prodtest", "1", "true")]
    public async Task GetSettings_EntryMissingOrInvalid_ShowsStoredTextAndDefaultInForce(string name, string? storedValue, string defaultValue)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await (
            storedValue is null ? Administration.RemoveBillingSettingAsync(name) : Administration.ChangeBillingSettingAsync(name, storedValue)
        );

        var setting = await ReadSettingAsync(admin, name);

        Assert.Equal((defaultValue, storedValue, false), (setting.Value, setting.StoredValue, setting.IsValid));
    }

    [Theory]
    [InlineData(StartingCreditsName, "+5", "5")]
    [InlineData("RenewalTolerance", "7", "7.00:00:00")]
    [InlineData("SubscriptionShareable.prodtest", "TRUE", "true")]
    public async Task GetSettings_ValidEntryInOtherSpelling_ShowsCanonicalValueAndStoredText(string name, string storedValue, string value)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await Administration.ChangeBillingSettingAsync(name, storedValue);

        var setting = await ReadSettingAsync(admin, name);

        Assert.Equal((value, storedValue, true), (setting.Value, setting.StoredValue, setting.IsValid));
    }

    [Fact]
    public async Task GetSettings_EntryMissingAndDefaultInOtherSpelling_ShowsCanonicalDefault()
    {
        const string name = "RenewalTolerance";
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"{{name}}":"7"}""") }
        );
        var admin = await SignInAdminAsync(api);
        await Administration.RemoveBillingSettingAsync(name);

        var setting = await ReadSettingAsync(admin, name);

        Assert.Equal(("7.00:00:00", null, false), (setting.Value, setting.StoredValue, setting.IsValid));
    }

    [Fact]
    public async Task GetSettings_EntryWithoutDefault_LeavesItOut()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await Administration.AddBillingSettingAsync("SubscriptionQuota.produnknown", "5");

        Assert.DoesNotContain((await admin.ReadSettingsAsync()).Settings, setting => setting.Name == "SubscriptionQuota.produnknown");
    }

    [Theory]
    [InlineData("00:00:07", 7)]
    [InlineData("00:01:00.001", 61)]
    public async Task GetSettings_CacheDuration_StatesItInFullSeconds(string cacheDuration, int expected)
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Billing:SettingsCacheDuration"] = cacheDuration }
        );
        var admin = await SignInAdminAsync(api);

        Assert.Equal(expected, (await admin.ReadSettingsAsync()).AppliesWithinSeconds);
    }

    [Theory]
    [InlineData(StartingCreditsName, "4711", "0")]
    [InlineData("RenewalTolerance", "01:30:00", "7.00:00:00")]
    [InlineData("SubscriptionQuota.prodtest", "50", "51")]
    [InlineData("SubscriptionShareable.prodtest", "true", "false")]
    public async Task ChangeSetting_ValidValue_StoresItAndRecordsAccountTimeAndBothValues(string name, string oldValue, string newValue)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var before = await ReadSettingAsync(admin, name);

        using var response = await admin.ChangeSettingAsync(name, newValue, oldValue);

        var setting = await AdminSettingSteps.ReadAsync<AdminSettingResponse>(response);
        Assert.Equal(before with { Value = newValue, StoredValue = newValue }, setting);
        Assert.Equal(setting, await ReadSettingAsync(admin, name));
        var now = api.TimeProvider.GetUtcNow();
        Assert.Equal(
            [new AdminSettingChangeResponse(oldValue, newValue, now.ToUnixTimeMilliseconds(), admin.DisplayName)],
            await admin.ReadSettingChangesAsync(name)
        );
        var change = Assert.Single(await BillingSettingQueries.ReadChangesAsync(api));
        Assert.Equal((name, admin.AccountId, now), (change.SettingName, change.AccountId, change.ChangedAt));
    }

    [Theory]
    [InlineData(StartingCreditsName, "4711", "-918273645")]
    [InlineData(StartingCreditsName, "4711", "1000001")]
    [InlineData(StartingCreditsName, "4711", "91827.3645")]
    [InlineData(StartingCreditsName, "4711", "918273645918273645")]
    [InlineData(StartingCreditsName, "4711", "01:00:00")]
    [InlineData(StartingCreditsName, "4711", "")]
    [InlineData("RenewalTolerance", "01:30:00", "7.00:00:01")]
    [InlineData("RenewalTolerance", "01:30:00", "-00:00:01")]
    [InlineData("RenewalTolerance", "01:30:00", "true")]
    [InlineData("SubscriptionQuota.prodtest", "50", "0")]
    [InlineData("SubscriptionShareable.prodtest", "true", "0")]
    public async Task ChangeSetting_ValueOutOfRangeOrOfWrongKind_RejectsWithoutChangeOrRecord(string name, string storedValue, string value)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var response = await admin.ChangeSettingAsync(name, value, storedValue);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.SettingValueInvalid);
        Assert.Equal(storedValue, await BillingSettingQueries.FindValueAsync(api, name));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
    }

    [Fact]
    public async Task ChangeSetting_SomeoneElseChangedItSinceTheRead_RejectsAndKeepsTheirValue()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var firstAdmin = await SignInAdminAsync(api);
        var secondAdmin = await SignInAdminAsync(api);
        using var firstResponse = await firstAdmin.ChangeSettingAsync(StartingCreditsName, "4712", "4711");
        Assert.Equal(HttpStatusCode.OK, firstResponse.StatusCode);

        using var secondResponse = await secondAdmin.ChangeSettingAsync(StartingCreditsName, "4713", "4711");

        await AssertProblemWithoutValuesAsync(secondResponse, HttpStatusCode.Conflict, TestProblemTypes.SettingChanged);
        Assert.Equal("4712", (await ReadSettingAsync(secondAdmin, StartingCreditsName)).Value);
        Assert.Equal(firstAdmin.AccountId, Assert.Single(await BillingSettingQueries.ReadChangesAsync(api)).AccountId);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"value":null,"expectedValue":"4711"}""")]
    public async Task ChangeSetting_MissingValue_ReturnsInvalidRequest(string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var response = await admin.PutSettingAsync(
            StartingCreditsName,
            body is null ? null : new StringContent(body, Encoding.UTF8, "application/json")
        );

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Theory]
    [InlineData("startingcredits")]
    [InlineData("UnknownSetting")]
    [InlineData("SubscriptionQuota.produnknown")]
    public async Task ChangeSetting_UnknownNameOrWrongCase_ReturnsNotFoundWithoutEntry(string name)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var change = await admin.ChangeSettingAsync(name, "4712", expectedValue: null);
        using var changes = await admin.SendAuthorizedAsync(HttpMethod.Get, AdminSettingSteps.GetChangesPath(name));

        await SyncTestDevice.AssertProblemAsync(change, HttpStatusCode.NotFound, TestProblemTypes.SettingNotFound);
        await SyncTestDevice.AssertProblemAsync(changes, HttpStatusCode.NotFound, TestProblemTypes.SettingNotFound);
        Assert.Null(await BillingSettingQueries.FindValueAsync(api, name));
    }

    [Fact]
    public async Task ChangeSetting_EntryLockedByManualChange_ReturnsServiceUnavailableInTimeWithoutChangeOrRecord()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Billing:LockTimeout"] = "00:00:00.100", ["Database:MaxRetryDelay"] = "00:00:00.010" }
        );
        var admin = await SignInAdminAsync(api);
        await using (await Administration.BeginBillingSettingChangeAsync(StartingCreditsName, "4713"))
        {
            // Less than a single attempt with the default command timeout of 30 s
            using var response = await admin
                .ChangeSettingAsync(StartingCreditsName, "4712", "4711")
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken);

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        Assert.Equal("4711", await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
    }

    [Fact]
    public async Task ChangeSetting_AccountDeletedMeanwhile_ReturnsAccountGoneWithoutChangeOrRecord()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await using var deletion = await Administration.BeginUserDeletionAsync(admin.AccountId);
        var change = admin.ChangeSettingAsync(StartingCreditsName, "4712", "4711");
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        using var response = await change;
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal("4711", await BillingSettingQueries.FindValueAsync(api, StartingCreditsName));
        Assert.Empty(await BillingSettingQueries.ReadChangesAsync(api));
    }

    [Fact]
    public async Task ListSettingChanges_SeveralChanges_ListsNewestFirstWithCurrentDisplayNameAndWithoutAccountId()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var firstChangeAt = api.TimeProvider.GetUtcNow().ToUnixTimeMilliseconds();
        await ChangeAsync(admin, StartingCreditsName, "4712", "4711");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await ChangeAsync(admin, StartingCreditsName, "4713", "4712");
        await ChangeAsync(admin, "SubscriptionQuota.prodtest", "51", "50");
        using var rename = await admin.SetDisplayNameAsync("Anna");
        Assert.Equal(HttpStatusCode.OK, rename.StatusCode);

        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, AdminSettingSteps.GetChangesPath(StartingCreditsName));

        Assert.Equal(
            [
                new AdminSettingChangeResponse("4712", "4713", firstChangeAt + 60_000, "Anna"),
                new AdminSettingChangeResponse("4711", "4712", firstChangeAt, "Anna"),
            ],
            (await AdminSettingSteps.ReadAsync<AdminSettingChangeListResponse>(response)).Changes
        );
        Assert.DoesNotContain(
            admin.AccountId.ToString(),
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken),
            StringComparison.OrdinalIgnoreCase
        );
    }

    [Fact]
    public async Task ListSettingChanges_AccountDeleted_KeepsRecordWithoutAccount()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        var changedAt = api.TimeProvider.GetUtcNow();
        await ChangeAsync(formerAdmin, StartingCreditsName, "4712", "4711");

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        Assert.Equal(
            [new AdminSettingChangeResponse("4711", "4712", changedAt.ToUnixTimeMilliseconds(), ChangedBy: null)],
            await admin.ReadSettingChangesAsync(StartingCreditsName)
        );
        Assert.Null(Assert.Single(await BillingSettingQueries.ReadChangesAsync(api)).AccountId);
        Assert.Equal("4712", (await ReadSettingAsync(admin, StartingCreditsName)).Value);
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static async Task<AdminSettingResponse> ReadSettingAsync(SyncTestDevice admin, string name) =>
        Assert.Single((await admin.ReadSettingsAsync()).Settings, setting => setting.Name == name);

    private static async Task ChangeAsync(SyncTestDevice admin, string name, string value, string expectedValue)
    {
        using var response = await admin.ChangeSettingAsync(name, value, expectedValue);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    // Nothing beyond these members, so neither the sent values nor the current one
    private static async Task AssertProblemWithoutValuesAsync(HttpResponseMessage response, HttpStatusCode statusCode, string problemType)
    {
        var problem = await SyncTestDevice.AssertProblemAsync(response, statusCode, problemType);
        Assert.Equal(["status", "title", "traceId", "type"], problem.EnumerateObject().Select(member => member.Name).Order(StringComparer.Ordinal));
    }
}
