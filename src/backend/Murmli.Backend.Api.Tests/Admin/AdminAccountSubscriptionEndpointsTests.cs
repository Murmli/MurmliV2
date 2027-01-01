using System.Net;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAccountSubscriptionEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task GetSubscriptions_BeforeAndAfterAPurchase_ReturnsNoneThenOnlyTheDocumentedFields()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await AdminAccountSteps.SignInAsync(api, "Anna");
        Assert.Empty((await admin.ReadAccountSubscriptionsAsync(device.AccountId)).Subscriptions);
        await SubscribeAsync(api, device.AuthUserId);

        using var response = await admin.GetAccountSubscriptionsAsync(device.AccountId);

        var start = ToMilliseconds(0);
        var end = ToMilliseconds(30);
        Assert.Equal(
            $$"""{"account":{"accountId":"{{device.AccountId}}","displayName":"Anna","createdAt":{{start}},"balance":50,"isPaidByOther":false,"isRefundLocked":false,"isLocked":false},"subscriptions":[{"productId":"prodtest","status":"active","periodStartsAt":{{start}},"periodEndsAt":{{end}},"paidPeriodStartsAt":{{start}},"paidPeriodEndsAt":{{end}},"refundedPeriodStartsAt":null,"isActive":true,"autoRenewalStatus":"will_renew","isListed":true,"isSandbox":true,"fetchedAt":{{start}}}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task GetSubscriptions_RunningRefundedUnlistedAndExpired_ReturnsTheStoredStateOfEachNewestPeriodFirst()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var expired = CreateExpiredSubscription("expired", -60, -30);
        api.RevenueCat.SetSubscriptions(
            device.AccountId,
            expired,
            CreateSubscription("unlisted", -10, 20),
            CreateSubscription("refunded", -5, 25)
        );
        await RefreshAsync(api, device.AuthUserId);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        var running = CreateSubscription("running", 1, 31);
        running["environment"] = "production";
        api.RevenueCat.SetSubscriptions(device.AccountId, expired, CreateExpiredSubscription("refunded", -5, 25), running);
        await RefreshAsync(api, device.AuthUserId);

        var result = await admin.ReadAccountSubscriptionsAsync(device.AccountId);

        Assert.Equal(
            [
                CreateResponse("active", 1, 31, isPaid: true, isActive: true, isSandbox: false),
                CreateResponse("expired", -5, 25, isPaid: true, isRefunded: true),
                CreateResponse(null, -10, 20, isPaid: true),
                CreateResponse("expired", -60, -30),
            ],
            result.Subscriptions
        );

        static AdminSubscriptionResponse CreateResponse(
            string? status,
            double startDay,
            double endDay,
            bool isPaid = false,
            bool isRefunded = false,
            bool isActive = false,
            bool isSandbox = true
        ) =>
            new(
                "prodtest",
                status,
                ToMilliseconds(startDay),
                ToMilliseconds(endDay),
                isPaid ? ToMilliseconds(startDay) : null,
                isPaid ? ToMilliseconds(endDay) : null,
                isRefunded ? ToMilliseconds(startDay) : null,
                isActive,
                "will_renew",
                IsListed: status is not null,
                isSandbox,
                FetchedAt: ToMilliseconds(1)
            );
    }

    [Fact]
    public async Task GetSubscriptions_EndPassed_IsActiveForTheTolerance()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await SubscribeAsync(api, device.AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30) + RenewalTolerance - TimeSpan.FromMilliseconds(1));
        Assert.True(await IsShownAsActiveAsync());

        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        Assert.False(await IsShownAsActiveAsync());

        async Task<bool> IsShownAsActiveAsync() =>
            Assert.Single((await admin.ReadAccountSubscriptionsAsync(device.AccountId)).Subscriptions).IsActive;
    }

    [Theory]
    [InlineData(true, HttpStatusCode.Gone, TestProblemTypes.AccountGone)]
    [InlineData(false, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound)]
    public async Task GetSubscriptions_DeletionStartsWhileReading_TellsTheOwnFromAnotherAccount(
        bool isOwnAccount,
        HttpStatusCode expectedStatusCode,
        string expectedProblemType
    )
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var accountId = isOwnAccount ? admin.AccountId : await api.GetMeAsync(SyncTestDevice.CreateAuthUserId());
        var administration = new DatabaseAdministration(connectionString);
        await using var subscriptions = await administration.LockSubscriptionsTableAgainstReadsAsync();
        var answer = admin.GetAccountSubscriptionsAsync(accountId);
        await administration.WaitForLockWaitersAsync(1);
        await using var deletionMarker = await administration.BeginUserDeletionMarkerAsync(accountId);
        await deletionMarker.CommitAsync();

        await subscriptions.CommitAsync();

        await answer.FailAsync(expectedStatusCode, expectedProblemType);
    }

    [Fact]
    public async Task SubscriptionEndpoints_MemberOfASharedSubscription_TellOnlyThatAnotherAccountPays()
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (_, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, memberCount: 1);

        var stored = await admin.ReadAccountSubscriptionsAsync(members[0].AccountId);
        var refreshed = await admin.ReadRefreshedSubscriptionsAsync(members[0].AccountId);

        Assert.Equal((true, 0), (stored.Account.IsPaidByOther, stored.Subscriptions.Count));
        Assert.Equal((true, 0), (refreshed.Account.IsPaidByOther, refreshed.Subscriptions.Count));
    }

    [Fact]
    public async Task RefreshSubscriptions_PurchaseTheAppNeverReported_StoresAndBooksItOnce()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        api.RevenueCat.SetSubscriptions(device.AccountId, CreateSubscription("sub1", 0, 30));

        var first = await admin.ReadRefreshedSubscriptionsAsync(device.AccountId);
        var bookings = (await CreditQueries.ReadAsync(api, device.AccountId)).Bookings;
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        var second = await admin.ReadRefreshedSubscriptionsAsync(device.AccountId);

        Assert.Equal((true, 50), (first.SubscriptionChanged, first.Account.Balance));
        Assert.Equal((false, 50), (second.SubscriptionChanged, second.Account.Balance));
        var fetched = Assert.Single(first.Subscriptions);
        Assert.Equal(("active", true, ToMilliseconds(0)), (fetched.Status, fetched.IsActive, fetched.FetchedAt));
        Assert.Equal(fetched with { FetchedAt = ToMilliseconds(1) }, Assert.Single(second.Subscriptions));
        Assert.Equal(bookings.Count, (await CreditQueries.ReadAsync(api, device.AccountId)).Bookings.Count);
    }

    [Fact]
    public async Task RefreshSubscriptions_RevenueCatUnavailable_ReportsItAndKeepsTheState()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await SubscribeAsync(api, device.AuthUserId);
        var before = await admin.ReadAccountSubscriptionsAsync(device.AccountId);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        api.RevenueCat.SetSubscriptions(device.AccountId, CreateExpiredSubscription("sub1", 0, 30));
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.TooManyRequests);

        await admin.RefreshAccountSubscriptionsAsync(device.AccountId).FailAsync(HttpStatusCode.BadGateway, TestProblemTypes.StoreUnavailable);

        var after = await admin.ReadAccountSubscriptionsAsync(device.AccountId);
        Assert.Equal((before.Account, Assert.Single(before.Subscriptions)), (after.Account, Assert.Single(after.Subscriptions)));
    }

    [Fact]
    public async Task RefreshSubscriptions_Repeated_LeavesTheLimitOfTheAccountUntouched()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["PurchaseReports:PerAccountPerMinute"] = "1" }
        );
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await admin.RefreshAccountSubscriptionsAsync(device.AccountId).SucceedAsync();
        await admin.RefreshAccountSubscriptionsAsync(device.AccountId).SucceedAsync();

        Assert.Equal(HttpStatusCode.OK, (await ReportPurchaseAsync(api, device.AuthUserId)).StatusCode);
    }

    [Fact]
    public async Task RefreshSubscriptions_ClientGoneDuringTheQuery_StoresTheState()
    {
        await using var api = await ApiHost.StartAsync(connectionString, configureServices: services => services.AddHttpContextAccessor());
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        api.RevenueCat.SetSubscriptions(device.AccountId, CreateSubscription("sub1", 0, 30));
        api.RevenueCat.BeforeAnswer = _ =>
        {
            var aborted = new TaskCompletionSource();
            api.Services.GetRequiredService<IHttpContextAccessor>().HttpContext!.RequestAborted.Register(aborted.SetResult);
            api.HttpClient.CancelPendingRequests();
            return aborted.Task;
        };

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => admin.RefreshAccountSubscriptionsAsync(device.AccountId));

        await api.WaitUntilAsync(() => IsActiveAsync(api, device.AccountId), TimeSpan.Zero);
    }

    [Fact]
    public async Task RefreshSubscriptions_WithoutAdminAccess_ReturnsForbiddenWithoutAskingRevenueCat()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var other = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await device.RefreshAccountSubscriptionsAsync(device.AccountId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AdminAccessMissing);
        await device.RefreshAccountSubscriptionsAsync(other.AccountId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AdminAccessMissing);

        Assert.Empty(api.RevenueCat.Requests);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("beingDeleted")]
    [InlineData("deleted")]
    public async Task SubscriptionEndpoints_AccountUnknownOrDeleted_ReturnNotFoundWithoutAskingRevenueCat(string state)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await SubscribeAsync(api, device.AuthUserId);
        var accountId = await AdminAccountSteps.EndAccountAsync(api, device, state);
        api.RevenueCat.ClearRequests();

        await admin.GetAccountSubscriptionsAsync(accountId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.RefreshAccountSubscriptionsAsync(accountId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);

        Assert.Empty(api.RevenueCat.Requests);
    }

    [Theory]
    [InlineData(true, HttpStatusCode.Gone, TestProblemTypes.AccountGone)]
    [InlineData(false, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound)]
    public async Task RefreshSubscriptions_DeletionStartsDuringTheQuery_TellsTheOwnFromAnotherAccount(
        bool isOwnAccount,
        HttpStatusCode expectedStatusCode,
        string expectedProblemType
    )
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = isOwnAccount ? admin : await SyncTestDevice.SignInAsync(api, firstSync: false);
        var (started, answer) = api.RevenueCat.HoldNextAnswer();
        var refresh = admin.RefreshAccountSubscriptionsAsync(device.AccountId);
        await started;
        await AdminAccountSteps.EndAccountAsync(api, device, "beingDeleted");

        answer.SetResult();

        await refresh.FailAsync(expectedStatusCode, expectedProblemType);
    }

    [Theory]
    [InlineData(AdminAccountSteps.SubscriptionsPath, null)]
    [InlineData(AdminAccountSteps.SubscriptionsPath, "{}")]
    [InlineData(AdminAccountSteps.SubscriptionRefreshesPath, null)]
    [InlineData(AdminAccountSteps.SubscriptionRefreshesPath, "{}")]
    public async Task SubscriptionEndpoints_WithoutAccountId_ReturnInvalidRequest(string path, string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        await admin.PostJsonAsync(path, body).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    private static long ToMilliseconds(double day) => Start.AddDays(day).ToUnixTimeMilliseconds();

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);
}
