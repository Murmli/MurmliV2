using System.Text.Json;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Sync.Protocol;
using static Murmli.Backend.Api.Tests.Infrastructure.AccountStatusSteps;

namespace Murmli.Backend.Api.Tests.Accounts;

public class AccountStatusTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const int StartingCredits = 4711;

    private static readonly TimeSpan DepletionTolerance = TimeSpan.FromMinutes(45);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task FirstSync_NewAccount_DeliversStatusTogetherWithThePersonalScope()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        var response = await device.SyncAsync(DataTypes, []);

        var record = Assert.Single(Assert.Single(response.Scopes).Records);
        Assert.Equal((SyncTestDevice.AccountStatusDataType, device.PersonalScopeId), (record.DataType, record.Id));
        Assert.Equal(
            ["mayWrite", "mayShare", "mayTakeOverOwnership", "reason", "refundLocked"],
            record.Fields.EnumerateObject().Select(field => field.Name)
        );
        Assert.Equal(("credits", false), (record.Fields.GetProperty("reason").GetString(), record.Fields.GetProperty("refundLocked").GetBoolean()));
    }

    [Fact]
    public async Task UnchangedSync_PersonalScopeOlderThanTheStatus_WritesAndDeliversIt()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await device.SyncAsync(DataTypes, []);
        await new DatabaseAdministration(connectionString).RemoveAccountStatusAsync(device.PersonalScopeId);

        var response = await device.SyncAsync(DataTypes, []);

        Assert.Equal("credits", Assert.Single(Assert.Single(response.Scopes).Records).Fields.GetProperty("reason").GetString());
        Assert.Empty((await device.SyncAsync(DataTypes, [])).Scopes);
    }

    [Fact]
    public async Task Sync_ChangeCommittedWhileTheRewriteWaits_WritesTheNewestAnswerAndUsesItForTheCommands()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
        var administration = new DatabaseAdministration(connectionString);
        await using var held = await administration.LockScopeRowAsync(device.PersonalScopeId);
        // The newest answer equals the stored status, so only a full state delivers it
        device.Token = null;
        var sync = device.SyncAsync(
            [.. DataTypes, "testNote"],
            [device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "note")]
        );
        await administration.WaitForLockWaitersAsync(1);

        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30);
        await held.CommitAsync();

        AssertResultFollowsTheStatus(await sync);
        Assert.Equal("credits", (await ReadStoredReasonAsync(api, device.AccountId)).Reason);
    }

    [Theory]
    [InlineData("subscription")]
    [InlineData("credits")]
    public async Task Sync_AnswerChangedByTimeOnly_RewritesStatusBeforeTheCommands(string reasonBefore)
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
        TimeSpan lastingFor;
        if (reasonBefore == "subscription")
        {
            api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
            await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
            lastingFor = TimeSpan.FromDays(30) + RevenueCatSteps.RenewalTolerance;
        }
        else
        {
            await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30, RevenueCatSteps.Start.AddDays(10));
            lastingFor = TimeSpan.FromDays(10);
        }

        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start + lastingFor - TimeSpan.FromMilliseconds(1));
        device.Token = null;
        var last = await device.SyncAsync(
            [.. DataTypes, "testNote"],
            [device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "last")]
        );
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        var response = await device.SyncAsync(
            [.. DataTypes, "testNote"],
            [device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "too late")]
        );

        Assert.Equal((reasonBefore, "none"), (GetReason(last), GetReason(response)));
        Assert.NotEqual(GetMayWrite(last), GetMayWrite(response));
        Assert.All([last, response], AssertResultFollowsTheStatus);
        Assert.Empty((await device.SyncAsync(DataTypes, [])).Scopes);
    }

    [Theory]
    [InlineData("RenewalTolerance")]
    [InlineData("DepletionTolerance")]
    public async Task Sync_ToleranceChangedInTheSettings_RewritesStatus(string setting)
    {
        await using var api = await StartAsync(cacheDuration: "00:00:01");
        var device = await SyncTestDevice.SignInAsync(api);
        if (setting == "RenewalTolerance")
        {
            await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
            api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
            await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
            api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(30).AddMinutes(60));
        }
        else
        {
            await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
            api.TimeProvider.Advance(TimeSpan.FromMinutes(30));
        }

        var reasonBefore = await SyncReasonAsync(device);
        await new DatabaseAdministration(connectionString).ChangeBillingSettingAsync(setting, "00:20:00");
        await Task.Delay(TimeSpan.FromSeconds(1.1), TestContext.Current.CancellationToken);

        Assert.Equal((setting == "RenewalTolerance" ? "subscription" : "credits", "none"), (reasonBefore, await SyncReasonAsync(device)));
    }

    [Theory]
    [InlineData("debit")]
    [InlineData("bookedExpiry")]
    [InlineData("unbookedExpiry")]
    public async Task Depletion_KeepsTheReasonForTheTolerance(string cause)
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        var depletedAt = RevenueCatSteps.Start.AddDays(10);
        if (cause == "debit")
        {
            api.TimeProvider.SetUtcNow(depletedAt);
            // Below 0, and a further debit is refused without moving the time of the depletion
            await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits + 5);
            api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
            Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, device.AccountId, "refused", 1));
        }
        else
        {
            await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
            await CreditSteps.GrantAsync(api, device.AccountId, "earlier", 20, depletedAt.AddDays(-1));
            await CreditSteps.GrantAsync(api, device.AccountId, "later", 30, depletedAt);
            api.TimeProvider.SetUtcNow(depletedAt.AddMinutes(30));
            if (cause == "bookedExpiry")
            {
                Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, device.AccountId));
            }
        }

        api.TimeProvider.SetUtcNow(depletedAt + DepletionTolerance - TimeSpan.FromMilliseconds(1));
        var reasonAtTheEnd = await SyncReasonAsync(device);
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        Assert.Equal(("credits", "none"), (reasonAtTheEnd, await SyncReasonAsync(device)));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Depletion_WithoutTolerance_ChangesTheReasonAtOnce(bool byExpiry)
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        var device = await SyncTestDevice.SignInAsync(api);
        if (byExpiry)
        {
            await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
            await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30, RevenueCatSteps.Start.AddDays(10));
            Assert.Equal("credits", await SyncReasonAsync(device));
            api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(10));
        }
        else
        {
            await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
        }

        Assert.Equal("none", await SyncReasonAsync(device));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Subscription_ProductWithoutQuota_HasTheSameReason(bool hasEntryWithoutDefault)
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        if (hasEntryWithoutDefault)
        {
            await new DatabaseAdministration(connectionString).AddBillingSettingAsync("SubscriptionQuota.prodmissing", "5");
        }

        var subscription = RevenueCatSteps.CreateSubscription("sub1", 0, 30);
        subscription["product_id"] = "prodmissing";
        api.RevenueCat.SetSubscriptions(device.AccountId, subscription);
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);

        Assert.Equal("subscription", await SyncReasonAsync(device));
    }

    [Fact]
    public async Task AccountWithoutBalance_HasReasonNone()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(device.AccountId);

        Assert.Equal("none", await SyncReasonAsync(device));
    }

    private static void AssertResultFollowsTheStatus(SyncResponse response) =>
        Assert.Equal(GetMayWrite(response) ? null : "accountMayNotWrite", Assert.Single(response.Results).Reason);

    private static bool GetMayWrite(SyncResponse response) => GetStatus(response).GetProperty("mayWrite").GetBoolean();

    private static string? GetReason(SyncResponse response) => GetStatus(response).GetProperty("reason").GetString();

    private static JsonElement GetStatus(SyncResponse response) =>
        response.Scopes.SelectMany(scope => scope.Records).Single(record => record.DataType == SyncTestDevice.AccountStatusDataType).Fields;

    private Task<ApiHost> StartAsync(
        string? depletionTolerance = null,
        string? cacheDuration = null
    ) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>
            {
                ["Billing:Defaults"] = depletionTolerance is null
                    ? ApiHost.BillingDefaults
                    : BillingDefaultsJson.With($$"""{"DepletionTolerance":"{{depletionTolerance}}"}"""),
                ["Billing:SettingsCacheDuration"] = cacheDuration ?? "00:01:00",
            },
            testDataTypes: true,
            usesRealAccountAccess: true
        );
}
