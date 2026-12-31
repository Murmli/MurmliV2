using System.Globalization;
using System.Net;
using System.Text;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAccountAiUsageEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    // The precision of a booking
    private static readonly TimeSpan Millisecond = TimeSpan.FromMilliseconds(1);

    private static readonly DateOnly FirstDay = new(2026, 1, 1);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData("2026-01-15", "2026-01-14T23:00:00Z", "2026-01-15T23:00:00Z")]
    [InlineData("2026-07-15", "2026-07-14T22:00:00Z", "2026-07-15T22:00:00Z")]
    [InlineData("2026-03-29", "2026-03-28T23:00:00Z", "2026-03-29T22:00:00Z")]
    [InlineData("2026-10-25", "2026-10-24T22:00:00Z", "2026-10-25T23:00:00Z")]
    public async Task GetAiUsage_OrdersAroundGermanMidnight_CountsEachOnItsGermanDay(string germanDay, string startOfDay, string startOfNextDay)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var day = ParseDay(germanDay);
        var start = ParseInstant(startOfDay);
        var end = ParseInstant(startOfNextDay);
        foreach (var startedAt in new[] { start - Millisecond, start, end - Millisecond, end })
        {
            api.TimeProvider.SetUtcNow(startedAt);
            Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, device.AccountId, startedAt.ToString("O"), 1));
        }

        var usageOfDay = await admin.ReadAccountAiUsageAsync(device.AccountId, day, day);
        var usageAroundDay = await admin.ReadAccountAiUsageAsync(device.AccountId, day.AddDays(-1), day.AddDays(1));

        Assert.Equal(2, usageOfDay.Orders);
        Assert.Equal([new AdminAccountAiUsageDayResponse(day, 2)], usageOfDay.Days);
        Assert.Equal(4, usageAroundDay.Orders);
        Assert.Equal(
            [
                new AdminAccountAiUsageDayResponse(day.AddDays(-1), 1),
                new AdminAccountAiUsageDayResponse(day, 2),
                new AdminAccountAiUsageDayResponse(day.AddDays(1), 1),
            ],
            usageAroundDay.Days
        );
    }

    [Fact]
    public async Task GetAiUsage_OrdersPaidByOthersOrByItself_CountForWhoStartedThemUntilThePayerIsDeleted()
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (payer, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, memberCount: 1);
        var member = members[0];
        await DebitAsync(payer, "of the payer");
        await DebitAsync(member, "paid by the payer");
        await member.LeaveSubscriptionAsync().SucceedAsync();
        await CreditSteps.CorrectAsync(api, member.AccountId, "credit", 10);
        await DebitAsync(member, "paid by itself");

        Assert.Equal((1, 2), (await CountOrdersAsync(admin, payer), await CountOrdersAsync(admin, member)));

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(payer.AuthUserId));

        Assert.Equal(1, await CountOrdersAsync(admin, member));

        async Task DebitAsync(SyncTestDevice device, string orderName) =>
            Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, device.AccountId, orderName, 1));
    }

    [Fact]
    public async Task GetAiUsage_OrderNotStartedAndCreditsCorrected_CountsNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        Assert.Equal(CreditDebitResult.NotStarted, await CreditSteps.DebitAsync(api, admin.AccountId, "order", 1, isStartable: false));
        Assert.Equal(CreditCorrectionResult.Booked, await CreditSteps.CorrectAsync(api, admin.AccountId, "deduction", -1));

        Assert.Equal(0, await CountOrdersAsync(admin, admin));
    }

    [Fact]
    public async Task GetAiUsage_EntryInASharedListRepeatedAndReversed_CountsOnceForTheAccountThatMadeIt()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var owner = await SyncTestDevice.SignInAsync(api);
        var listId = await SharedSubscriptionSteps.CreateListAsync(api, owner);
        var creator = await SyncTestDevice.SignInAsync(api);
        await SharingSteps.AddMemberAsync(api, owner, creator, listId);
        await ItemRefinementSteps.AddRawItemAsync(api, creator, listId);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal(1, await CountOrdersAsync(admin, creator));

        api.AiProvider.AnswerWithText("no result");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(2, api.AiProvider.Requests.Count);
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, creator.AccountId));
        Assert.Equal(1, await CountOrdersAsync(admin, creator));
        Assert.Equal(0, await CountOrdersAsync(admin, owner));
    }

    [Fact]
    public async Task GetAiUsage_DayWithoutOrders_ReturnsNothingButNumbersPerDay()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await CreditSteps.DebitAsync(api, admin.AccountId, "order", 1);

        using var response = await PostAsync(admin, $$"""{"accountId":"{{admin.AccountId}}","from":"2025-12-31","to":"2026-01-01"}""");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(
            """{"from":"2025-12-31","to":"2026-01-01","orders":1,"days":[{"day":"2025-12-31","orders":0},{"day":"2026-01-01","orders":1}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Theory]
    [InlineData("2026-01-31T22:59:59Z", "2026-01-02", "2026-01-31")]
    [InlineData("2026-01-31T23:00:00Z", "2026-01-03", "2026-02-01")]
    public async Task GetAiUsage_NoPeriod_ReturnsLast30DaysUpToTodayInGermany(string now, string expectedFrom, string expectedTo)
    {
        await using var api = await ApiHost.StartAsync(connectionString, timeProvider: new FakeTimeProvider(ParseInstant(now)));
        var admin = await SignInAdminAsync(api);
        await CreditSteps.DebitAsync(api, admin.AccountId, "order", 1);

        var usage = await admin.ReadAccountAiUsageAsync(admin.AccountId);

        Assert.Equal((ParseDay(expectedFrom), ParseDay(expectedTo), 30), (usage.From, usage.To, usage.Days.Count));
        Assert.Equal(new AdminAccountAiUsageDayResponse(usage.To, 1), usage.Days[^1]);
    }

    [Theory]
    [InlineData("2026-01-01", "2027-01-01", 366)]
    [InlineData("0001-01-01", "0001-01-02", 2)]
    [InlineData("9999-12-29", "9999-12-30", 2)]
    public async Task GetAiUsage_LongestAndOutermostPeriods_ListsEveryDayOnce(string from, string to, int expectedDayCount)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        var usage = await admin.ReadAccountAiUsageAsync(admin.AccountId, ParseDay(from), ParseDay(to));

        Assert.Equal(Enumerable.Range(0, expectedDayCount).Select(ParseDay(from).AddDays), usage.Days.Select(day => day.Day));
        Assert.Equal(ParseDay(to), usage.Days[^1].Day);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"from":"2026-02-10","to":"2026-02-10"}""")]
    [InlineData("""{"accountId":"ACCOUNT","from":"2026-02-10"}""")]
    [InlineData("""{"accountId":"ACCOUNT","to":"2026-02-10"}""")]
    [InlineData("""{"accountId":"ACCOUNT","from":"2026-02-10","to":"2026-02-09"}""")]
    [InlineData("""{"accountId":"ACCOUNT","from":"2026-01-01","to":"2027-01-02"}""")]
    [InlineData("""{"accountId":"ACCOUNT","from":"9999-12-31","to":"9999-12-31"}""")]
    public async Task GetAiUsage_AccountMissingOrPeriodNotAllowed_ReturnsInvalidRequest(string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        await PostAsync(admin, body?.Replace("ACCOUNT", admin.AccountId.ToString()))
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("beingDeleted")]
    [InlineData("deleted")]
    public async Task GetAiUsage_AccountUnknownOrDeleted_ReturnsNotFound(string state)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 1);
        var accountId = state == "unknown" ? Guid.NewGuid() : device.AccountId;
        if (state != "unknown")
        {
            api.AuthService.ResponseStatusCode = state == "deleted" ? HttpStatusCode.NoContent : HttpStatusCode.ServiceUnavailable;
            Assert.Equal(state == "deleted" ? HttpStatusCode.NoContent : HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));
        }

        await admin.GetAccountAiUsageAsync(accountId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
    }

    [Theory]
    [InlineData(true, HttpStatusCode.Gone, TestProblemTypes.AccountGone)]
    [InlineData(false, HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound)]
    public async Task GetAiUsage_DeletionStartsDuringTheCount_TellsTheOwnFromAnotherAccount(
        bool isOwnAccount,
        HttpStatusCode expectedStatusCode,
        string expectedProblemType
    )
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var accountId = isOwnAccount ? admin.AccountId : await api.GetMeAsync(SyncTestDevice.CreateAuthUserId());
        await using var bookings = await administration.LockCreditBookingsTableAgainstReadsAsync();
        var usage = admin.GetAccountAiUsageAsync(accountId);
        await administration.WaitForLockWaitersAsync(1);
        await using var deletionMarker = await administration.BeginUserDeletionMarkerAsync(accountId);
        await deletionMarker.CommitAsync();

        await bookings.CommitAsync();

        await usage.FailAsync(expectedStatusCode, expectedProblemType);
    }

    private static DateTimeOffset ParseInstant(string instant) => DateTimeOffset.Parse(instant, CultureInfo.InvariantCulture);

    private static DateOnly ParseDay(string day) => DateOnly.ParseExact(day, "O", CultureInfo.InvariantCulture);

    private static async Task<long> CountOrdersAsync(SyncTestDevice admin, SyncTestDevice device) =>
        (await admin.ReadAccountAiUsageAsync(device.AccountId, FirstDay, FirstDay)).Orders;

    private static Task<HttpResponseMessage> PostAsync(SyncTestDevice admin, string? body) =>
        admin.PostAsync(AdminAccountSteps.AiUsagePath, body is null ? null : new StringContent(body, Encoding.UTF8, "application/json"));

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);
}
