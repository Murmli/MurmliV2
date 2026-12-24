using System.Net;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using OpenTelemetry.Logs;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Subscriptions;

public class SubscriptionRefreshTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string OtherAuthUserId = "AuthUser0000000000000000000002";

    private const string StoreUnavailable = "tag:murmli.de,2026:store-unavailable";

    // Of the product that RevenueCatSteps uses
    private const int Quota = 50;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task ReportPurchase_NewSubscription_StoresItAndBooksOnce()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        Assert.False(await RefreshAsync(api, AuthUserId));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));

        Assert.True(await RefreshAsync(api, AuthUserId));
        Assert.False(await RefreshAsync(api, AuthUserId));

        Assert.True(await IsActiveAsync(api, accountId));
        var stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal((accountId, "sub1", "prodtest", "sandbox"), (stored.AccountId, stored.Id, stored.ProductId, stored.Environment));
        Assert.Equal((Start, Start.AddDays(30)), (stored.PaidPeriodStartsAt, stored.PaidPeriodEndsAt));
        var booking = (await CreditQueries.ReadAsync(api, accountId)).GetBooking(CreditSteps.StartingCreditsExpiryOperationId);
        Assert.Equal(CreditExpiryCause.Subscription, booking.Cause);
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Fact]
    public async Task ReportPurchase_CommitAnswerLost_ReportsTheChange()
    {
        var commits = new LostCommitAnswer();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(commits))
        );
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        commits.CommitsUntilLoss = 1;

        Assert.True(await RefreshAsync(api, AuthUserId));

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task ReportPurchase_ClientGoneDuringTheQuery_StoresTheState()
    {
        await using var api = await ApiHost.StartAsync(connectionString, configureServices: services => services.AddHttpContextAccessor());
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        api.RevenueCat.BeforeAnswer = _ =>
        {
            var aborted = new TaskCompletionSource();
            api.Services.GetRequiredService<IHttpContextAccessor>().HttpContext!.RequestAborted.Register(aborted.SetResult);
            api.HttpClient.CancelPendingRequests();
            return aborted.Task;
        };

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => ReportPurchaseAsync(api, AuthUserId));

        for (var attempt = 0; attempt < 200 && !await IsActiveAsync(api, accountId); attempt++)
        {
            await Task.Delay(20, TestContext.Current.CancellationToken);
        }

        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task ReportPurchase_ManyAtOnceOnTwoInstances_ChangesOnce()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var second = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, revenueCat: api.RevenueCat);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));

        var results = await Task.WhenAll(Enumerable.Range(0, 20).Select(index => RefreshAsync(index % 2 == 0 ? api : second, AuthUserId)));

        Assert.Single(results, hasChanged => hasChanged);
        Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings, booking => booking.Kind == CreditBookingKind.Expiry);
    }

    [Theory]
    [InlineData("423")]
    [InlineData("429")]
    [InlineData("500")]
    [InlineData("401")]
    [InlineData("unreachable")]
    [InlineData("notJson")]
    [InlineData("withoutItems")]
    [InlineData("withoutRequiredField")]
    [InlineData("tooSlow")]
    public async Task ReportPurchase_RevenueCatUnavailable_ReportsItAndKeepsState(string failure)
    {
        const string revenueCatContent = "ContentOfRevenueCat";
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["RevenueCat:RequestTimeout"] = failure == "tooSlow" ? "00:00:00.200" : "00:00:20" },
            logRecords: logRecords
        );
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        if (failure == "tooSlow")
        {
            api.RevenueCat.BeforeAnswer = _ => Task.Delay(Timeout.InfiniteTimeSpan, TestContext.Current.CancellationToken);
        }
        else
        {
            await RefreshAsync(api, AuthUserId);
            api.RevenueCat.Failure = _ =>
                failure switch
                {
                    "unreachable" => throw new HttpRequestException(revenueCatContent),
                    "notJson" => new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(revenueCatContent) },
                    "withoutItems" => new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent("""{"items":null}""") },
                    "withoutRequiredField" => new HttpResponseMessage(HttpStatusCode.OK)
                    {
                        Content = new StringContent("""{"items":[{"id":"ContentOfRevenueCat","environment":"sandbox"}]}"""),
                    },
                    _ => new HttpResponseMessage(Enum.Parse<HttpStatusCode>(failure)) { Content = new StringContent(revenueCatContent) },
                };
        }

        var report = await ReportPurchaseAsync(api, AuthUserId);

        Assert.Equal((HttpStatusCode.BadGateway, StoreUnavailable), (report.StatusCode, report.ProblemType));
        Assert.Equal(failure != "tooSlow", await IsActiveAsync(api, accountId));
        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "RevenueCatRequestFailed");
        Assert.DoesNotContain(logRecords, logRecord => TestTelemetry.Describe(logRecord).Contains(revenueCatContent, StringComparison.Ordinal));
    }

    [Fact]
    public async Task ReportPurchase_WrongProject_IsNoEmptyState()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.NotFound);

        Assert.Equal(HttpStatusCode.BadGateway, (await ReportPurchaseAsync(api, AuthUserId)).StatusCode);

        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task ReportPurchase_MoreOftenThanAllowed_IsRateLimitedPerAccount()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["PurchaseReports:PerAccountPerMinute"] = "2" }
        );
        await api.GetMeAsync(AuthUserId);
        await api.GetMeAsync(OtherAuthUserId);
        await RefreshAsync(api, AuthUserId);
        await RefreshAsync(api, AuthUserId);

        var limited = await ReportPurchaseAsync(api, AuthUserId);

        Assert.Equal((HttpStatusCode.TooManyRequests, true), (limited.StatusCode, limited.HasRetryAfter));
        await RefreshAsync(api, OtherAuthUserId);
    }

    [Fact]
    public async Task ReportPurchase_AccountUnknown_ReportsAccountGone()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        Assert.Equal(HttpStatusCode.Gone, (await ReportPurchaseAsync(api, AuthUserId)).StatusCode);

        Assert.Empty(api.RevenueCat.Requests);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Refresh_AccountIsOnlyAnAlias_FindsSubscriptionsOnEveryPage(bool findsAliases)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.FindsAliases = findsAliases;
        api.RevenueCat.PageSize = 1;
        api.RevenueCat.Customers[AnonymousId] = new(
            AnonymousId,
            [$"{accountId}"],
            [CreateSubscription("sub1", 0, 30), CreateExpiredSubscription("sub2", -60, -30), CreateSubscription("sub3", 0, 20)]
        );

        Assert.True(await RefreshAsync(api, AuthUserId));

        Assert.Equal(["sub1", "sub2", "sub3"], (await ReadSubscriptionsAsync(api)).Select(subscription => subscription.Id));
    }

    [Fact]
    public async Task Refresh_SearchFindsCustomerOfAnotherAccount_IgnoresIt()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.FindsAliases = false;
        api.RevenueCat.Customers[$"{otherAccountId}"] = new($"{otherAccountId}", [$"{accountId}"], [CreateSubscription("sub1", 0, 30)]);

        Assert.False(await RefreshAsync(api, AuthUserId));

        Assert.False(await IsActiveAsync(api, accountId));
    }

    // A slow clock sees the answer to the end of the period before that end
    [Theory]
    [InlineData(600)]
    [InlineData(-20)]
    public async Task Refresh_EndPassedWithoutReportedEnd_KeepsTheSubscriptionActiveForTheTolerance(int secondsAfterTheEnd)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddSeconds(secondsAfterTheEnd));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30, "status_added_later", givesAccess: false));
        await RefreshAsync(api, AuthUserId);
        var isActiveWithoutAccess = await IsActiveAsync(api, accountId);
        api.RevenueCat.SetSubscriptions(accountId);
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30) + RenewalTolerance - TimeSpan.FromMilliseconds(1));
        var isActiveWithEmptyList = await IsActiveAsync(api, accountId);

        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        Assert.Equal((true, true, false), (isActiveWithoutAccess, isActiveWithEmptyList, await IsActiveAsync(api, accountId)));
    }

    [Fact]
    public async Task Refresh_EndReported_EndsTheSubscriptionAtOnceWithoutRefund()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));

        Assert.True(await RefreshAsync(api, AuthUserId));

        Assert.False(await IsActiveAsync(api, accountId));
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt);
    }

    [Fact]
    public async Task Refresh_NoLongerListedDuringItsPeriod_EndsTheSubscriptionAtOnceWithoutRefund()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId);

        Assert.True(await RefreshAsync(api, AuthUserId));

        Assert.False(await IsActiveAsync(api, accountId));
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt);
    }

    [Theory]
    [InlineData("paused")]
    [InlineData("in_billing_retry")]
    [InlineData("unknown")]
    public async Task Refresh_NoAccessDuringItsPeriodWithoutReportedEnd_EndsTheSubscriptionAtOnceAndBooksNothing(string status)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await UseCreditsOfSubscriptionAsync(api);
        var balance = await CreditSteps.GetBalanceAsync(api, accountId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30, status, givesAccess: false));

        Assert.True(await RefreshAsync(api, AuthUserId));

        Assert.False(await IsActiveAsync(api, accountId));
        Assert.False(await IsLockedAsync(api, accountId));
        Assert.Equal(balance, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt);
    }

    [Fact]
    public async Task Refresh_WithoutKnownEnd_KeepsTheSubscriptionActive()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, null));
        await RefreshAsync(api, AuthUserId);

        api.TimeProvider.SetUtcNow(Start.AddDays(900));

        Assert.True(await IsActiveAsync(api, accountId));
    }

    // RevenueCat does not document whether it moves the start and the end while the grace period of a store runs
    [Theory]
    [InlineData(0, 30)]
    [InlineData(0, 36)]
    [InlineData(30, 36)]
    public async Task GracePeriodOfTheStore_IsActiveButUnpaidUntilThePaymentShows(double startDay, double endDay)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(31));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", startDay, endDay, "in_grace_period"));

        await RefreshAsync(api, AuthUserId);

        api.TimeProvider.SetUtcNow(Start.AddDays(34));
        Assert.True(await IsActiveAsync(api, accountId));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        var stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal((Start, Start.AddDays(30)), (stored.PaidPeriodStartsAt, stored.PaidPeriodEndsAt));

        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", startDay, endDay));
        await RefreshAsync(api, AuthUserId);
        Assert.False(await IsActiveAsync(api, accountId));
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt);

        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        await RefreshAsync(api, AuthUserId);
        stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal((Start.AddDays(30), Start.AddDays(60)), (stored.PaidPeriodStartsAt, stored.PaidPeriodEndsAt));
        Assert.True(await IsActiveAsync(api, accountId));
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Theory]
    [InlineData("trialing", false)]
    [InlineData("active", true)]
    [InlineData("status_added_later", false)]
    public async Task Refresh_AccessWithoutConfirmedPayment_IsActiveWithoutPaidPeriodAndBooksNothing(string status, bool isPaymentPending)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var balance = await CreditSteps.GetBalanceAsync(api, accountId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30, status, isPaymentPending: isPaymentPending));

        await RefreshAsync(api, AuthUserId);

        Assert.True(await IsActiveAsync(api, accountId));
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).PaidPeriodStartsAt);
        Assert.Equal(balance, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Fact]
    public async Task Refresh_PeriodExtended_MovesItsPaidEnd()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 33));

        Assert.True(await RefreshAsync(api, AuthUserId));

        var stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal((Start, Start.AddDays(33)), (stored.PaidPeriodStartsAt, stored.PaidPeriodEndsAt));
    }

    [Fact]
    public async Task Refresh_EarlierPeriodShown_KeepsTheLastPaidPeriod()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", -5, 25));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", -20, 10));

        await RefreshAsync(api, AuthUserId);

        var stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal((Start.AddDays(-5), Start.AddDays(25)), (stored.PaidPeriodStartsAt, stored.PaidPeriodEndsAt));
    }

    // Google Play reports a subscription as active for a while after the end of an unpaid period
    [Fact]
    public async Task Refresh_StillActiveAfterTheEnd_IsNoNewPeriodAndEndsWithTheTolerance()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddMinutes(10));

        Assert.False(await RefreshAsync(api, AuthUserId));

        Assert.True(await IsActiveAsync(api, accountId));
        api.TimeProvider.SetUtcNow(Start.AddDays(30) + RenewalTolerance);
        Assert.False(await IsActiveAsync(api, accountId));
    }

    [Theory]
    [InlineData("nothing", 30)]
    [InlineData("reversed", 30)]
    [InlineData("otherLot", 30)]
    [InlineData("used", 30)]
    [InlineData("used", 10)]
    [InlineData("usedAndExpired", 30)]
    public async Task Refund_PaidPeriodRunning_BooksItsExpiryAndDecidesOnTheLock(string use, double reportedEndDay)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "other", 70, Start.AddDays(use == "otherLot" ? 20 : 40));
        if (use == "usedAndExpired")
        {
            await CreditSteps.ExecuteAsync(
                api,
                accountId,
                (balance, cancellationToken) => balance.TryGrantQuotaAsync("sub1", Start.AddDays(-25), Start.AddDays(5), 40, cancellationToken)
            );
        }

        if (use != "nothing")
        {
            await CreditSteps.DebitAsync(api, accountId, "order", 8);
        }

        if (use == "reversed")
        {
            await CreditSteps.ReverseAsync(api, accountId, "order");
        }

        api.TimeProvider.SetUtcNow(Start.AddDays(10));
        // The first access after its date books the expiry of a lot
        await CreditSteps.GetBalanceAsync(api, accountId);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, reportedEndDay));

        Assert.True(await RefreshAsync(api, AuthUserId));

        var stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal(Start, stored.RefundedPeriodStartsAt);
        Assert.Null(stored.ActiveUntil);
        var isLocked = use is "used" or "usedAndExpired";
        Assert.Equal(isLocked, await IsLockedAsync(api, accountId));
        Assert.Equal(
            isLocked ? 0
                : use == "otherLot" ? 62
                : 70,
            await CreditSteps.GetBalanceAsync(api, accountId)
        );
        var booking = (await CreditQueries.ReadAsync(api, accountId)).GetBooking($"store-refund:sub1:{Start.ToUnixTimeMilliseconds()}");
        Assert.Equal(CreditExpiryCause.StoreRefund, booking.Cause);
    }

    [Fact]
    public async Task Refund_RepeatedOrReportedAsActiveAgain_ChangesNothingUntilTheNextPaidPeriod()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await RefundWithUsedCreditsAsync(api);
        await CreditSteps.GrantAsync(api, accountId, "later", 5);

        Assert.False(await RefreshAsync(api, AuthUserId));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).ActiveUntil);
        Assert.True(await IsLockedAsync(api, accountId));

        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 36, "in_grace_period"));
        await RefreshAsync(api, AuthUserId);
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).ActiveUntil);
        Assert.True(await IsLockedAsync(api, accountId));

        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        await RefreshAsync(api, AuthUserId);
        Assert.True(await IsActiveAsync(api, accountId));
        Assert.False(await IsLockedAsync(api, accountId));
        Assert.Equal(Quota + 5, await CreditSteps.GetBalanceAsync(api, accountId));

        api.TimeProvider.SetUtcNow(Start.AddDays(40));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 30, 60));
        await RefreshAsync(api, AuthUserId);
        Assert.Equal(Start.AddDays(30), Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt);
    }

    [Fact]
    public async Task Refresh_SecondSubscriptionAfterARefund_UpdatesTheLock()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await RefundWithUsedCreditsAsync(api);
        Assert.True(await IsLockedAsync(api, accountId));

        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30), CreateSubscription("sub2", 5, 35));
        await RefreshAsync(api, AuthUserId);

        Assert.False(await IsLockedAsync(api, accountId));
        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task Refresh_RefundAndSecondSubscriptionInOneAnswer_AppliesTheRefundFirst()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await UseCreditsOfSubscriptionAsync(api);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30), CreateSubscription("sub2", 10, 40));

        await RefreshAsync(api, AuthUserId);

        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings, booking => booking.Cause == CreditExpiryCause.StoreRefund);
        Assert.False(await IsLockedAsync(api, accountId));
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Refresh_RefundAndSecondSubscriptionWithoutAccess_StaysLocked(bool isSecondListed)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await UseCreditsOfSubscriptionAsync(api);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30), CreateSubscription("sub2", 5, 35));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(
            accountId,
            isSecondListed
                ? [CreateExpiredSubscription("sub1", 0, 30), CreateExpiredSubscription("sub2", 5, 35)]
                : [CreateExpiredSubscription("sub1", 0, 30)]
        );

        await RefreshAsync(api, AuthUserId);

        Assert.True(await IsLockedAsync(api, accountId));
        Assert.All(await ReadSubscriptionsAsync(api), subscription => Assert.Null(subscription.ActiveUntil));
    }

    [Theory]
    [InlineData(59, false)]
    [InlineData(61, true)]
    public async Task Refund_ReportedShortlyBeforeTheEnd_IsTheRegularEnd(int secondsBeforeEnd, bool isRefund)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddSeconds(-secondsBeforeEnd));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));

        await RefreshAsync(api, AuthUserId);

        Assert.Equal(isRefund, Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt is not null);
    }

    [Fact]
    public async Task Refund_BookingFails_StoresNoStateAndIsBookedByTheNextRefresh()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        var administration = new DatabaseAdministration(connectionString);
        await CreditSteps.DebitAsync(api, accountId, "order", 8);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));
        await administration.FailWritesAsync("billing.bookings", "INSERT", "NEW.kind = 'expiry'", "23514");
        Assert.NotEqual(HttpStatusCode.OK, (await ReportPurchaseAsync(api, AuthUserId)).StatusCode);
        Assert.True(await IsActiveAsync(api, accountId));
        Assert.False(await IsLockedAsync(api, accountId));
        await administration.StopFailingWritesAsync();

        Assert.True(await RefreshAsync(api, AuthUserId));

        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).ActiveUntil);
        Assert.True(await IsLockedAsync(api, accountId));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Refresh_OlderAnswerArrivesLast_KeepsTheNewerState(bool hasStateBefore)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        if (hasStateBefore)
        {
            api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 1));
            await RefreshAsync(api, AuthUserId);
        }

        var (olderRefresh, answer) = await StartDelayedRefreshAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        answer.SetResult();

        Assert.Equal((HttpStatusCode.OK, (bool?)false), await olderRefresh);

        Assert.Equal(Start.AddDays(30), Assert.Single(await ReadSubscriptionsAsync(api)).PeriodEndsAt);
    }

    [Fact]
    public async Task Refresh_StateFromAnInstanceWhoseClockRunsAhead_HasToBeRepeated()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var ahead = await ApiHost.StartAsync(
            connectionString,
            timeProvider: new FakeTimeProvider(Start.AddSeconds(30)),
            revenueCat: api.RevenueCat
        );
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", -60, -30));
        await RefreshAsync(ahead, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", -60, -30), CreateSubscription("sub2", 0, 30));

        var report = await ReportPurchaseAsync(api, AuthUserId);

        Assert.Equal((HttpStatusCode.BadGateway, StoreUnavailable), (report.StatusCode, report.ProblemType));
        api.TimeProvider.Advance(TimeSpan.FromSeconds(30));
        Assert.True(await RefreshAsync(api, AuthUserId));
        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task Refresh_DeletionStartsDuringTheQuery_StoresNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        var (refresh, answer) = await StartDelayedRefreshAsync(api);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(AuthUserId));

        answer.SetResult();

        Assert.Equal(HttpStatusCode.Gone, (await refresh).StatusCode);
        Assert.Empty(await ReadSubscriptionsAsync(api));
    }

    [Fact]
    public async Task Refresh_WhileAccountsAreDeletedAndDebited_NeitherFailsNorDeadlocks()
    {
        var logRecords = new List<LogRecord>();
        // A stopped server no longer adds records
        await using (var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords))
        {
            for (var round = 0; round < 20; round++)
            {
                var authUserId = $"AuthUserA{round:D20}";
                var otherAuthUserId = $"AuthUserB{round:D20}";
                var accountId = await api.GetMeAsync(authUserId);
                var otherAccountId = await api.GetMeAsync(otherAuthUserId);
                // Both customers list the same subscriptions, the worst case of a transfer
                JsonObject[] subscriptions = [CreateSubscription($"a{round}", 0, 30), CreateSubscription($"b{round}", 0, 30)];
                api.RevenueCat.SetSubscriptions(accountId, subscriptions);
                api.RevenueCat.SetSubscriptions(otherAccountId, subscriptions);
                // Two accounts that grant the same quota at once can fail with 23505, which is not the subject here
                await RefreshAsync(api, otherAuthUserId);
                var reportsBefore = Enumerable
                    .Range(0, 6)
                    .Select(index => ReportPurchaseAsync(api, index % 2 == 0 ? authUserId : otherAuthUserId))
                    .ToList();
                var deletion = api.DeleteMeAsync(authUserId);
                var reportsAfter = Enumerable
                    .Range(0, 6)
                    .Select(index => ReportPurchaseAsync(api, index % 2 == 0 ? authUserId : otherAuthUserId))
                    .ToList();
                var debits = Enumerable.Range(0, 3).Select(index => CreditSteps.DebitAsync(api, otherAccountId, $"order-{index}", 3)).ToList();

                var reports = await Task.WhenAll([.. reportsBefore, .. reportsAfter]);

                Assert.All(reports, report => Assert.True(report.StatusCode is HttpStatusCode.OK or HttpStatusCode.Gone, $"{report.StatusCode}"));
                Assert.Equal(HttpStatusCode.NoContent, await deletion);
                await Task.WhenAll(debits);
            }

            Assert.Equal(40, (await ReadSubscriptionsAsync(api)).Count);
        }

        Assert.DoesNotContain(logRecords, logRecord => logRecord.Exception is not null);
    }

    private static async Task<Guid> RefundWithUsedCreditsAsync(ApiHost api)
    {
        var accountId = await UseCreditsOfSubscriptionAsync(api);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        return accountId;
    }

    private static async Task<Guid> UseCreditsOfSubscriptionAsync(ApiHost api)
    {
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await CreditSteps.DebitAsync(api, accountId, "order", 8);
        api.TimeProvider.SetUtcNow(Start.AddDays(10));
        return accountId;
    }

    private static async Task<(Task<(HttpStatusCode StatusCode, bool? HasChanged)> Refresh, TaskCompletionSource Answer)> StartDelayedRefreshAsync(
        ApiHost api
    )
    {
        var (started, answer) = api.RevenueCat.HoldNextAnswer();
        var refresh = ReportAsync();
        await started;
        return (refresh, answer);

        async Task<(HttpStatusCode, bool?)> ReportAsync()
        {
            var report = await ReportPurchaseAsync(api, AuthUserId);
            return (report.StatusCode, report.SubscriptionChanged);
        }
    }
}
