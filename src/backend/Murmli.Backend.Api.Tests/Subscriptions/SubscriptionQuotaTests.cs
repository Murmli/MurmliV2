using System.Net;
using System.Text.Json.Nodes;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;
using OpenTelemetry.Logs;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Subscriptions;

public class SubscriptionQuotaTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string OtherAuthUserId = "AuthUser0000000000000000000002";

    private const int StartingCredits = 11;

    // Of the product that RevenueCatSteps uses
    private const int Quota = 50;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private readonly List<LogRecord> logRecords = [];

    [Fact]
    public async Task Refresh_FirstPeriodReportedOftenAtOnce_GrantsItsQuotaOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));

        await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => RefreshAsync(api, AuthUserId)));
        await RefreshAsync(api, AuthUserId);

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([(StartingCredits, 0), (Quota, Quota)], credits.Rests);
        var lot = credits.GetLot(Quota);
        Assert.Equal(("sub1", Start, Start.AddDays(30)), (lot.SubscriptionId, lot.PeriodStartsAt, lot.ExpiresAt));
        Assert.Equal(3, credits.Bookings.Count);
    }

    [Fact]
    public async Task Refresh_RenewalReportedLateAndOften_GrantsItsQuotaOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await CreditSteps.DebitAsync(api, accountId, "order", 40);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        await RefreshAsync(api, AuthUserId);
        Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, accountId, "gap", 1));
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddHours(5));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));

        await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => RefreshAsync(api, AuthUserId)));

        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal([Start, Start.AddDays(30)], QuotaLots(credits).Select(lot => lot.PeriodStartsAt!.Value).Order());
        Assert.Equal(-10, Assert.Single(credits.Bookings, booking => booking.Cause == CreditExpiryCause.Date).Amount);
    }

    [Theory]
    [InlineData(0, 30)]
    [InlineData(30, 36)]
    public async Task Refresh_GracePeriodOfTheStore_GrantsOnceThePaymentShows(double shownStartDay, double shownEndDay)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(31));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", shownStartDay, shownEndDay, "in_grace_period"));
        await RefreshAsync(api, AuthUserId);
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));

        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        await RefreshAsync(api, AuthUserId);
        await RefreshAsync(api, AuthUserId);

        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Refresh_RenewalSeenByTheReconciliation_GrantsItsQuotaOnce(bool hasOtherTriggers)
    {
        await using var api = await StartApiAsync();
        await using var second = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, revenueCat: api.RevenueCat);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddMinutes(1));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        var triggers = new List<Func<Task>> { () => RunAsync(second) };
        if (hasOtherTriggers)
        {
            await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));
            triggers.AddRange([() => RefreshAsync(api, AuthUserId), () => RunAsync(api)]);
        }

        await Task.WhenAll(triggers.Select(trigger => trigger()));

        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Equal(2, QuotaLots(await CreditQueries.ReadAsync(api, accountId)).Count());
    }

    [Fact]
    public async Task Refresh_PeriodExtended_MovesTheExpiryDateOfAnOpenLot()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 31));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
        api.TimeProvider.SetUtcNow(Start.AddDays(31));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 33));

        await RefreshAsync(api, AuthUserId);

        Assert.True(await IsActiveAsync(api, accountId));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Single(QuotaLots(await CreditQueries.ReadAsync(api, accountId)));
    }

    [Theory]
    [InlineData("overdraft", true)]
    [InlineData("partlyReversed", true)]
    [InlineData("earlierPeriod", true)]
    [InlineData("earlierPeriodReversed", false)]
    [InlineData("startingCredits", false)]
    public async Task Refund_DifferentHistories_BooksTheExpiryAndDecidesOnTheLock(string history, bool isLocked)
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        if (history == "startingCredits")
        {
            await CreditSteps.DebitAsync(api, accountId, "order", StartingCredits + 3);
        }

        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        if (history != "startingCredits")
        {
            await CreditSteps.DebitAsync(api, accountId, "order", history == "overdraft" ? Quota + 5 : 7);
        }

        if (history == "partlyReversed")
        {
            await CreditSteps.DebitAsync(api, accountId, "order-2", 7);
        }

        if (history.EndsWith("Reversed", StringComparison.Ordinal))
        {
            await CreditSteps.ReverseAsync(api, accountId, "order");
        }

        var refundedStartDay = history.StartsWith("earlierPeriod", StringComparison.Ordinal) ? 30 : 0;
        api.TimeProvider.SetUtcNow(Start.AddDays(refundedStartDay));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", refundedStartDay, refundedStartDay + 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", refundedStartDay, refundedStartDay + 30));

        await RefreshAsync(api, AuthUserId);

        Assert.Equal(isLocked, await IsLockedAsync(api, accountId));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings, booking => booking.Cause == CreditExpiryCause.StoreRefund);
    }

    [Fact]
    public async Task Refund_EarlierPeriodUsedByAnotherAccount_DoesNotLock()
    {
        await using var api = await StartApiAsync();
        var earlierAccountId = await api.GetMeAsync(AuthUserId);
        var accountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.SetSubscriptions(earlierAccountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await CreditSteps.DebitAsync(api, earlierAccountId, "order", 7);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(earlierAccountId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        await RefreshAsync(api, OtherAuthUserId);
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 30, 60));

        await RefreshAsync(api, OtherAuthUserId);

        Assert.False(await IsLockedAsync(api, accountId));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Fact]
    public async Task Refund_OrderReversedLater_KeepsBalanceAndLock()
    {
        await using var api = await StartApiAsync();
        var accountId = await RefundWithUsedCreditsAsync(api);

        await CreditSteps.ReverseAsync(api, accountId, "order");
        await RefreshAsync(api, AuthUserId);

        Assert.True(await IsLockedAsync(api, accountId));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Theory]
    [InlineData("samePeriodExtended", true, 0)]
    [InlineData("laterPeriod", false, Quota)]
    [InlineData("newSubscription", false, Quota)]
    [InlineData("newSubscriptionOfUnknownProduct", false, 0)]
    public async Task Refresh_PaymentAfterARefund_UpdatesLockAndQuota(string payment, bool isLocked, int balance)
    {
        await using var api = await StartApiAsync();
        var accountId = await RefundWithUsedCreditsAsync(api);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(
            accountId,
            payment switch
            {
                "samePeriodExtended" => [CreateSubscription("sub1", 0, 60)],
                "laterPeriod" => [CreateSubscription("sub1", 30, 60)],
                "newSubscription" => [CreateExpiredSubscription("sub1", 0, 30), CreateSubscription("sub2", 30, 60)],
                _ => [CreateExpiredSubscription("sub1", 0, 30), CreateSubscriptionOf("prodlater", 30, 60)],
            }
        );

        await RefreshAsync(api, AuthUserId);
        await RefreshAsync(api, AuthUserId);

        Assert.Equal(isLocked, await IsLockedAsync(api, accountId));
        Assert.Equal(balance, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Fact]
    public async Task Refresh_RenewalAfterARefundSeenByTheReconciliation_UpdatesLockAndQuota()
    {
        await using var api = await StartApiAsync();
        var accountId = await RefundWithUsedCreditsAsync(api);
        api.TimeProvider.SetUtcNow(Start.AddDays(29.5));
        await RunAsync(api);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddHours(1));

        await RunAsync(api);

        Assert.False(await IsLockedAsync(api, accountId));
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
    }

    [Theory]
    [InlineData(null, 77)]
    [InlineData("SubscriptionQuota.prodlater", 55)]
    public async Task Refresh_ProductWithoutDefault_LogsItAndGrantsTheRunningPeriodOnceItHasOne(string? entryWithoutDefault, int laterBalance)
    {
        Guid accountId;
        var revenueCat = new RevenueCatHttpMessageHandler();
        await using (var api = await StartApiAsync(revenueCat: revenueCat))
        {
            if (entryWithoutDefault is not null)
            {
                await new DatabaseAdministration(connectionString).AddBillingSettingAsync(entryWithoutDefault, "55");
            }

            accountId = await api.GetMeAsync(AuthUserId);
            revenueCat.SetSubscriptions(accountId, CreateSubscriptionOf("prodlater", 0, 30));
            await RefreshAsync(api, AuthUserId);

            Assert.True(await IsActiveAsync(api, accountId));
            Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        }

        var logRecord = Assert.Single(logRecords, record => record.EventId.Name == "SubscriptionQuotaMissing");
        Assert.Equal((LogLevel.Error, "SubscriptionQuota.prodlater"), (logRecord.LogLevel, logRecord.Attributes!.ToDictionary()["SettingName"]));
        Assert.Null(TestTelemetry.FindUserId(logRecord));
        Assert.Equal(default, logRecord.TraceId);

        await using var restartedApi = await StartApiAsync(""","SubscriptionQuota.prodlater":77""", revenueCat);
        await RefreshAsync(restartedApi, AuthUserId);
        await RefreshAsync(restartedApi, AuthUserId);

        Assert.Equal(laterBalance, await CreditSteps.GetBalanceAsync(restartedApi, accountId));
    }

    [Fact]
    public async Task Refresh_PeriodAlreadyOver_GrantsNothing()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));

        await RefreshAsync(api, AuthUserId);

        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).PaidPeriodStartsAt);
        Assert.Equal([(StartingCredits, StartingCredits)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
    }

    [Fact]
    public async Task Refresh_DefaultAddedAfterThePeriod_GrantsNothing()
    {
        Guid accountId;
        var revenueCat = new RevenueCatHttpMessageHandler();
        await using (var api = await StartApiAsync(revenueCat: revenueCat))
        {
            accountId = await api.GetMeAsync(AuthUserId);
            revenueCat.SetSubscriptions(accountId, CreateSubscriptionOf("prodlater", 0, 30));
            await RefreshAsync(api, AuthUserId);
        }

        await using var restartedApi = await StartApiAsync(""","SubscriptionQuota.prodlater":77""", revenueCat);
        restartedApi.TimeProvider.SetUtcNow(Start.AddDays(30));

        await RefreshAsync(restartedApi, AuthUserId);

        Assert.Empty(QuotaLots(await CreditQueries.ReadAsync(restartedApi, accountId)));
    }

    [Fact]
    public async Task Refund_PeriodShownWithAPastEndBefore_IsStillBooked()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(10));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 9));
        await RefreshAsync(api, AuthUserId);
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, accountId));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 9));

        await RefreshAsync(api, AuthUserId);

        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Single((await CreditQueries.ReadAsync(api, accountId)).Bookings, booking => booking.Cause == CreditExpiryCause.StoreRefund);
    }

    [Fact]
    public async Task Refresh_QuotaSettingChanged_AppliesFromTheNextPeriod()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await new DatabaseAdministration(connectionString).ChangeBillingSettingAsync("SubscriptionQuota.prodtest", "33");
        await using var second = await StartApiAsync(revenueCat: api.RevenueCat);
        await RefreshAsync(second, AuthUserId);
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(second, accountId));
        second.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));

        await RefreshAsync(second, AuthUserId);

        Assert.Equal(33, await CreditSteps.GetBalanceAsync(second, accountId));
    }

    [Fact]
    public async Task Refresh_SubscriptionMovedToAnotherAccount_GrantsThePeriodOnlyOnce()
    {
        Guid otherAccountId;
        await using (var api = await StartApiAsync())
        {
            var accountId = await api.GetMeAsync(AuthUserId);
            otherAccountId = await api.GetMeAsync(OtherAuthUserId);
            api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
            await RefreshAsync(api, AuthUserId);
            api.RevenueCat.SetSubscriptions(accountId);
            api.RevenueCat.SetSubscriptions(otherAccountId, CreateSubscription("sub1", 0, 30));

            await RefreshAsync(api, OtherAuthUserId);
            await RefreshAsync(api, AuthUserId);

            Assert.Equal((false, true), (await IsActiveAsync(api, accountId), await IsActiveAsync(api, otherAccountId)));
            Assert.Equal(
                (Quota, 0),
                (await CreditSteps.GetBalanceAsync(api, accountId), await CreditSteps.GetBalanceAsync(api, otherAccountId))
            );
        }

        var logRecord = Assert.Single(logRecords, record => record.EventId.Name == "QuotaGrantedToOtherAccount");
        Assert.Equal(otherAccountId, logRecord.Attributes!.ToDictionary()["UserId"]);
    }

    [Fact]
    public async Task Refresh_NewPeriodUnderSeveralAccountsAtOnce_GrantsItToOneAndStoresTheOthersWhenRepeated()
    {
        await using var api = await StartApiAsync();
        var administration = new DatabaseAdministration(connectionString);
        string[] authUserIds = [.. Enumerable.Range(10, 4).Select(index => $"AuthUser00000000000000000000{index}")];
        var accountIds = await Task.WhenAll(authUserIds.Select(authUserId => api.GetMeAsync(authUserId)));
        foreach (var accountId in accountIds)
        {
            api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        }

        Task<PurchaseReport>[] reports;
        // Every unit has looked for the lot when the table lock stops its first insert
        await using (await administration.LockCreditBookingsTableAsync())
        {
            reports = [.. authUserIds.Select(authUserId => ReportPurchaseAsync(api, authUserId))];
            await administration.WaitForLockWaitersAsync(reports.Length);
        }

        Assert.Single(await Task.WhenAll(reports), report => report.StatusCode == HttpStatusCode.OK);
        Assert.Single(await ReadSubscriptionsAsync(api));
        foreach (var authUserId in authUserIds)
        {
            await RefreshAsync(api, authUserId);
        }

        Assert.Equal(authUserIds.Length, (await ReadSubscriptionsAsync(api)).Count);
        Assert.Equal(Quota, (await Task.WhenAll(accountIds.Select(accountId => CreditSteps.GetBalanceAsync(api, accountId)))).Sum());
    }

    [Fact]
    public async Task Refund_RacingWithDebits_DecidesOnTheLockConsistently()
    {
        await using var api = await StartApiAsync();
        for (var round = 10; round < 30; round++)
        {
            var authUserId = $"AuthUser00000000000000000000{round}";
            var accountId = await api.GetMeAsync(authUserId);
            api.RevenueCat.SetSubscriptions(accountId, CreateSubscription($"sub{round}", 0, 30));
            await RefreshAsync(api, authUserId);
            api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription($"sub{round}", 0, 30));

            var refund = RefreshAsync(api, authUserId);
            var debits = await Task.WhenAll(Enumerable.Range(0, 3).Select(index => CreditSteps.DebitAsync(api, accountId, $"order-{index}", 1)));
            await refund;

            Assert.Equal(debits.Contains(CreditDebitResult.Booked), await IsLockedAsync(api, accountId));
            Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        }
    }

    private static JsonObject CreateSubscriptionOf(string productId, double startDay, double endDay)
    {
        var subscription = CreateSubscription("sub2", startDay, endDay);
        subscription["product_id"] = productId;
        return subscription;
    }

    private static IEnumerable<CreditLot> QuotaLots(StoredCredits credits) => credits.Lots.Where(lot => lot.Kind == CreditBookingKind.Quota);

    private static async Task<Guid> RefundWithUsedCreditsAsync(ApiHost api)
    {
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await CreditSteps.DebitAsync(api, accountId, "order", 7);
        api.TimeProvider.SetUtcNow(Start.AddDays(1));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        Assert.True(await IsLockedAsync(api, accountId));
        return accountId;
    }

    private Task<ApiHost> StartApiAsync(string moreDefaults = "", RevenueCatHttpMessageHandler? revenueCat = null) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>
            {
                ["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{StartingCredits}}{{moreDefaults}}}"""),
            },
            logRecords: logRecords,
            revenueCat: revenueCat
        );
}
