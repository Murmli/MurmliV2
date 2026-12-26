using System.Buffers.Binary;
using System.Buffers.Text;
using System.Net;
using System.Text.Json;
using Murmli.Backend.Api.Credits;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Credits;

public class CreditEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string CreditsPath = "/v1/credits";

    private const string BookingsPath = "/v1/credits/bookings";

    private const string PriceName = "RefineShoppingListItemPrice";

    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private static readonly DateTimeOffset ExpiryDate = Start.AddDays(10);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task CreditEndpoints_StartingCredits_ReturnBalanceWithLotAndPriceAndTheirBooking()
    {
        await using var api = await StartApiAsync(startingCredits: 30);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        Assert.Equal(
            """{"balance":30,"origin":"own","lots":[{"remaining":30,"expiresAt":null}],"period":null,"prices":[{"actionKind":"refineShoppingListItem","price":3}]}""",
            await ReadBodyAsync(device, CreditsPath)
        );
        Assert.Equal(
            $$"""{"bookings":[{"kind":"startingCredits","cause":null,"actionKind":null,"amount":30,"bookedAt":{{Start.ToUnixTimeMilliseconds()}}}],"nextCursor":null}""",
            await ReadBodyAsync(device, BookingsPath)
        );
    }

    [Fact]
    public async Task CreditEndpoints_Corrections_ReturnTheirAmountsWithoutReasonAndAuthor()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var author = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.CorrectAsync(api, device.AccountId, "credit", 30, "first reason", author.AccountId);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.CorrectAsync(api, device.AccountId, "deduction", -10, "second reason", author.AccountId);

        Assert.Equal(
            """{"balance":20,"origin":"own","lots":[{"remaining":20,"expiresAt":null}],"period":null,"prices":[{"actionKind":"refineShoppingListItem","price":3}]}""",
            await ReadBodyAsync(device, CreditsPath)
        );
        Assert.Equal(
            $$"""{"bookings":[{"kind":"correction","cause":null,"actionKind":null,"amount":-10,"bookedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}}},{"kind":"correction","cause":null,"actionKind":null,"amount":30,"bookedAt":{{Start.ToUnixTimeMilliseconds()}}}],"nextCursor":null}""",
            await ReadBodyAsync(device, BookingsPath)
        );
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task CreditEndpoints_AccountWithoutCredits_ReturnZeroAndEmptyHistory(bool hasBalanceRow)
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        if (!hasBalanceRow)
        {
            await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(device.AccountId);
        }

        var credits = await GetCreditsAsync(device);
        var page = await GetBookingsAsync(device);

        Assert.Equal(0, credits.Balance);
        Assert.Empty(credits.Lots);
        Assert.Empty(page.Bookings);
        Assert.Null(page.NextCursor);
    }

    [Fact]
    public async Task GetCredits_BalanceBelowZero_ReturnsLotBelowZero()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 14);

        var credits = await GetCreditsAsync(device);

        Assert.Equal(-4, credits.Balance);
        Assert.Equal([new CreditLotResponse(-4, ExpiryDate.ToUnixTimeMilliseconds())], credits.Lots);
    }

    [Fact]
    public async Task GetCredits_SeveralLots_ReturnsThoseWithRestInOrderOfUse()
    {
        await using var api = await StartApiAsync(startingCredits: 40);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "latest", 30, ExpiryDate.AddDays(2));
        await CreditSteps.GrantAsync(api, device.AccountId, "later", 20, ExpiryDate.AddDays(1));
        await CreditSteps.GrantAsync(api, device.AccountId, "earliest", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 15);

        var credits = await GetCreditsAsync(device);

        Assert.Equal(85, credits.Balance);
        Assert.Equal(
            [
                new CreditLotResponse(15, ExpiryDate.AddDays(1).ToUnixTimeMilliseconds()),
                new CreditLotResponse(30, ExpiryDate.AddDays(2).ToUnixTimeMilliseconds()),
                new CreditLotResponse(40, null),
            ],
            credits.Lots
        );
        Assert.Equal(new CreditPeriodResponse(10, ExpiryDate.ToUnixTimeMilliseconds()), credits.Period);
    }

    [Fact]
    public async Task GetCredits_SubscriptionRenewedLate_ReturnsPeriodUntilItsEndAndAgainAfterTheRenewal()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
        var firstPeriod = new CreditPeriodResponse(50, Start.AddDays(30).ToUnixTimeMilliseconds());

        var credits = await GetCreditsAsync(device);
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 50);
        var usedUpCredits = await GetCreditsAsync(device);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        var creditsBeforeRenewal = await GetCreditsAsync(device);
        api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 30, 60));
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
        var renewedCredits = await GetCreditsAsync(device);

        Assert.Equal(firstPeriod, credits.Period);
        Assert.Equal([new CreditLotResponse(50, firstPeriod.EndsAt)], credits.Lots);
        Assert.Equal(firstPeriod, usedUpCredits.Period);
        Assert.Empty(usedUpCredits.Lots);
        Assert.Null(creditsBeforeRenewal.Period);
        Assert.Equal(new CreditPeriodResponse(50, Start.AddDays(60).ToUnixTimeMilliseconds()), renewedCredits.Period);
    }

    [Fact]
    public async Task GetCredits_ProductWithoutQuota_ReturnsNoPeriod()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var subscription = RevenueCatSteps.CreateSubscription("sub1", 0, 30);
        subscription["product_id"] = "prodother";
        api.RevenueCat.SetSubscriptions(device.AccountId, subscription);
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);

        var credits = await GetCreditsAsync(device);

        Assert.True(await RevenueCatSteps.IsActiveAsync(api, device.AccountId));
        Assert.Null(credits.Period);
        Assert.Empty(credits.Lots);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task CreditEndpoints_LotReachesItsExpiryDate_AgreeInAnyOrder(bool historyFirst)
    {
        await using var api = await StartApiAsync(startingCredits: 5);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddMilliseconds(-1));
        Assert.Equal(15, (await GetCreditsAsync(device)).Balance);
        Assert.DoesNotContain((await GetBookingsAsync(device)).Bookings, booking => booking.Kind == "expiry");
        api.TimeProvider.SetUtcNow(ExpiryDate);

        var pageBeforeBalance = historyFirst ? await GetBookingsAsync(device) : null;
        var credits = await GetCreditsAsync(device);
        var page = pageBeforeBalance ?? await GetBookingsAsync(device);

        Assert.Equal(5, credits.Balance);
        Assert.Equal([new CreditLotResponse(5, null)], credits.Lots);
        Assert.Equal(new CreditBookingResponse("expiry", "date", null, -10, ExpiryDate.ToUnixTimeMilliseconds()), page.Bookings[0]);
        Assert.Equal([-10, 5, 10], page.Bookings.Select(booking => booking.Amount).Order());
    }

    [Fact]
    public async Task CreditEndpoints_LotBelowZeroExpires_ShowBookingThatRaisesBalance()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 14);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddHours(1));

        var page = await GetBookingsAsync(device);
        var credits = await GetCreditsAsync(device);

        Assert.Equal(new CreditBookingResponse("expiry", "date", null, 4, ExpiryDate.ToUnixTimeMilliseconds()), page.Bookings[0]);
        Assert.Equal(0, credits.Balance);
        Assert.Empty(credits.Lots);
    }

    [Fact]
    public async Task CreditEndpoints_SimultaneousRequestsAfterExpiryDate_BookExpiryOnce()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        api.TimeProvider.SetUtcNow(ExpiryDate);

        var credits = Task.WhenAll(Enumerable.Range(0, 5).Select(_ => GetCreditsAsync(device)));
        var pages = Task.WhenAll(Enumerable.Range(0, 5).Select(_ => GetBookingsAsync(device)));

        Assert.All(await credits, response => Assert.Equal(0, response.Balance));
        Assert.All(await pages, page => Assert.Equal([-10, 10], page.Bookings.Select(booking => booking.Amount)));
    }

    [Fact]
    public async Task GetBookings_DebitReversalAndRefund_NameActionKindAndCause()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 3);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.ReverseAsync(api, device.AccountId, "order");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.RefundAsync(api, device.AccountId, "quota");

        var page = await GetBookingsAsync(device);

        Assert.Equal(
            [
                new CreditBookingResponse("expiry", "storeRefund", null, -10, Start.AddMinutes(3).ToUnixTimeMilliseconds()),
                new CreditBookingResponse("reversal", null, "refineShoppingListItem", 3, Start.AddMinutes(2).ToUnixTimeMilliseconds()),
                new CreditBookingResponse("debit", null, "refineShoppingListItem", -3, Start.AddMinutes(1).ToUnixTimeMilliseconds()),
                new CreditBookingResponse("quota", null, null, 10, Start.ToUnixTimeMilliseconds()),
            ],
            page.Bookings
        );
    }

    [Fact]
    public async Task GetBookings_ReversalIntoExpiredLot_ShowsReversalAndNewExpiry()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 3);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddDays(1));
        await CreditSteps.ReverseAsync(api, device.AccountId, "order");

        var page = await GetBookingsAsync(device);

        // The reversal and the expiry it causes carry the same time, so either can stand first
        Assert.Equal([("expiry", -3), ("reversal", 3)], page.Bookings.Take(2).Select(booking => (booking.Kind, booking.Amount)).Order());
        Assert.Equal([-7, -3, 10], page.Bookings.Skip(2).Select(booking => booking.Amount));
        Assert.Equal(0, (await GetCreditsAsync(device)).Balance);
    }

    [Fact]
    public async Task GetBookings_ExpiryWithoutChangeOfBalance_IsNotReturned()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota-1", 10, ExpiryDate);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.DebitAsync(api, device.AccountId, "order", 15);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await CreditSteps.GrantAsync(api, device.AccountId, "quota-2", 5);
        var creditsBefore = await GetCreditsAsync(device);
        await CreditSteps.RefundAsync(api, device.AccountId, "quota-1");

        var page = await GetBookingsAsync(device);
        var credits = await GetCreditsAsync(device);

        Assert.Equal([-5, 5], creditsBefore.Lots.Select(lot => lot.Remaining));
        Assert.Empty(credits.Lots);
        Assert.Equal((0, 0), (creditsBefore.Balance, credits.Balance));
        Assert.Equal([5, -15, 10], page.Bookings.Select(booking => booking.Amount));
    }

    [Fact]
    public async Task GetBookings_SeveralPagesWithEqualTimes_ReturnsEachBookingOnceWhileNewOnesArrive()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "expiring", 1000, ExpiryDate);
        for (var amount = 1; amount < 100; amount++)
        {
            await CreditSteps.GrantAsync(api, device.AccountId, $"grant-{amount}", amount);
            // Finer than the cursor: all grants stay within the same millisecond
            api.TimeProvider.Advance(TimeSpan.FromTicks(50));
        }

        api.TimeProvider.SetUtcNow(ExpiryDate.AddMilliseconds(-1));
        var first = await GetBookingsAsync(device);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddHours(1));
        await CreditSteps.GrantAsync(api, device.AccountId, "new", 5000);
        var second = await GetBookingsAsync(device, first.NextCursor);
        var refreshed = await GetBookingsAsync(device);

        Assert.Equal((50, 50), (first.Bookings.Count, second.Bookings.Count));
        Assert.Null(second.NextCursor);
        Assert.Equal([.. Enumerable.Range(1, 99), 1000], first.Bookings.Concat(second.Bookings).Select(booking => booking.Amount).Order());
        Assert.Equal([5000, -1000], refreshed.Bookings.Take(2).Select(booking => booking.Amount));
    }

    [Fact]
    public async Task GetBookings_EarlierBookingCommittedBetweenPages_NeitherRepeatsNorHidesOthers()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        for (var amount = 1; amount <= 60; amount++)
        {
            api.TimeProvider.SetUtcNow(Start.AddMinutes(amount));
            await CreditSteps.GrantAsync(api, device.AccountId, $"grant-{amount}", amount);
        }

        var first = await GetBookingsAsync(device);
        api.TimeProvider.AdjustTime(Start.AddMinutes(30.5));
        await CreditSteps.GrantAsync(api, device.AccountId, "late-1", 1000);
        api.TimeProvider.AdjustTime(Start.AddMinutes(6.5));
        await CreditSteps.GrantAsync(api, device.AccountId, "late-2", 2000);
        var second = await GetBookingsAsync(device, first.NextCursor);

        Assert.Equal(Enumerable.Range(11, 50).Reverse(), first.Bookings.Select(booking => booking.Amount));
        Assert.Equal([10, 9, 8, 7, 2000, 6, 5, 4, 3, 2, 1], second.Bookings.Select(booking => booking.Amount));
    }

    [Fact]
    public async Task GetBookings_OtherAccount_NeverReturnsForeignBookings()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var otherDevice = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, otherDevice.AccountId, "grant", 7);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        for (var index = 0; index < 51; index++)
        {
            await CreditSteps.GrantAsync(api, device.AccountId, $"grant-{index}", 1);
        }

        var foreignCursor = (await GetBookingsAsync(device)).NextCursor;
        var page = await GetBookingsAsync(otherDevice);
        var pageAfterForeignCursor = await GetBookingsAsync(otherDevice, foreignCursor);

        Assert.NotNull(foreignCursor);
        Assert.Equal([7], page.Bookings.Select(booking => booking.Amount));
        Assert.Equal([7], pageAfterForeignCursor.Bookings.Select(booking => booking.Amount));
        Assert.Equal(7, (await GetCreditsAsync(otherDevice)).Balance);
    }

    [Fact]
    public async Task GetBookings_InvalidCursor_ReturnsInvalidRequest()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        string[] cursors =
        [
            "",
            "abc",
            "%2B%2F",
            CreateCursor(-1),
            CreateCursor(DateTimeOffset.MaxValue.ToUnixTimeMilliseconds() + 1),
            CreateCursor(long.MaxValue),
            CreateCursor(0) + "AAAA",
            CreateCursor(0)[..^2],
            $"{CreateCursor(0)}&cursor={CreateCursor(0)}",
        ];

        await Assert.AllAsync(
            cursors,
            async cursor =>
            {
                using var response = await device.SendAuthorizedAsync(HttpMethod.Get, $"{BookingsPath}?cursor={cursor}");
                await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
            }
        );
    }

    [Fact]
    public async Task GetBookings_CursorAtTheEdgesOfTime_IsAccepted()
    {
        await using var api = await StartApiAsync(startingCredits: 5);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        var beforeFirstTime = await GetBookingsAsync(device, CreateCursor(0));
        var beforeLastTime = await GetBookingsAsync(device, CreateCursor(DateTimeOffset.MaxValue.ToUnixTimeMilliseconds()));

        Assert.Empty(beforeFirstTime.Bookings);
        Assert.Single(beforeLastTime.Bookings);
    }

    [Fact]
    public async Task GetBookings_KindsOfNewerVersion_AreReturnedAsStored()
    {
        await using var api = await StartApiAsync(startingCredits: 5);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await new DatabaseAdministration(connectionString).SetCreditBookingKindsAsync(device.AccountId, "futureKind", "futureCause", "futureAction");

        var booking = Assert.Single((await GetBookingsAsync(device)).Bookings);

        Assert.Equal(("futureKind", "futureCause", "futureAction"), (booking.Kind, booking.Cause, booking.ActionKind));
    }

    [Fact]
    public async Task GetCredits_PriceChanged_ReturnsPriceThatDebitsUseWithoutRestart()
    {
        await using var api = await StartApiAsync(startingCredits: 100, ("Billing:SettingsCacheDuration", "00:00:01"));
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await ItemRefinementSteps.RunAsync(api);
        var creditsBefore = await GetCreditsAsync(device);
        await new DatabaseAdministration(connectionString).ChangeBillingSettingAsync(PriceName, "8");
        await Task.Delay(TimeSpan.FromMilliseconds(1100), TestContext.Current.CancellationToken);

        var credits = await GetCreditsAsync(device);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        api.AiProvider.AnswerWithText("no result");
        await ItemRefinementSteps.RunAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        api.AiProvider.AnswerWithOutage();
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal([new ActionPriceResponse("refineShoppingListItem", 3)], creditsBefore.Prices);
        Assert.Equal([new ActionPriceResponse("refineShoppingListItem", 8)], credits.Prices);
        var bookings = (await CreditQueries.ReadAsync(api, device.AccountId)).Bookings;
        Assert.Equal([100, -3, 3, -8], bookings.OrderBy(booking => booking.BookedAt).Select(booking => booking.Amount));
    }

    [Theory]
    [InlineData(CreditsPath)]
    [InlineData(BookingsPath)]
    public async Task CreditEndpoints_DueExpiryNotBookableInTime_ReturnServiceUnavailable(string path)
    {
        await using var api = await StartApiAsync(
            configuration: [("Billing:LockTimeout", "00:00:00.100"), ("Database:MaxRetryDelay", "00:00:00.010")]
        );
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        api.TimeProvider.SetUtcNow(ExpiryDate);
        await using (await new DatabaseAdministration(connectionString).LockCreditBalanceAsync(device.AccountId))
        {
            using var response = await device.SendAuthorizedAsync(HttpMethod.Get, path);

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
            Assert.NotNull(response.Headers.RetryAfter);
        }

        Assert.Equal(0, (await GetCreditsAsync(device)).Balance);
    }

    [Theory]
    [InlineData(CreditsPath)]
    [InlineData(BookingsPath)]
    public async Task CreditEndpoints_WithoutAccount_ReturnAccountGone(string path)
    {
        await using var api = await StartApiAsync();

        using var response = await SyncTestDevice.WithoutAccount(api).SendAuthorizedAsync(HttpMethod.Get, path);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
    }

    [Theory]
    [InlineData(CreditsPath)]
    [InlineData(BookingsPath)]
    public async Task CreditEndpoints_WithoutToken_ReturnUnauthorized(string path)
    {
        await using var api = await StartApiAsync();

        using var response = await api.HttpClient.GetAsync(path, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData(CreditsPath)]
    [InlineData(BookingsPath)]
    public async Task CreditEndpoints_AccountDeletionStarted_ReturnAccountGone(string path)
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));

        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, path);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
    }

    private static async Task<string> ReadBodyAsync(SyncTestDevice device, string path)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, path);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
    }

    private static async Task<CreditsResponse> GetCreditsAsync(SyncTestDevice device) =>
        JsonSerializer.Deserialize<CreditsResponse>(await ReadBodyAsync(device, CreditsPath), JsonSerializerOptions.Web)!;

    private static async Task<CreditBookingListResponse> GetBookingsAsync(SyncTestDevice device, string? cursor = null) =>
        JsonSerializer.Deserialize<CreditBookingListResponse>(
            await ReadBodyAsync(device, cursor is null ? BookingsPath : $"{BookingsPath}?cursor={cursor}"),
            JsonSerializerOptions.Web
        )!;

    private static string CreateCursor(long time)
    {
        var bytes = new byte[24];
        BinaryPrimitives.WriteInt64BigEndian(bytes, time);
        return Base64Url.EncodeToString(bytes);
    }

    private Task<ApiHost> StartApiAsync(int startingCredits = 0, params (string Key, string? Value)[] configuration)
    {
        var values = configuration.ToDictionary();
        values["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{startingCredits}},"{{PriceName}}":3}""");
        return ApiHost.StartAsync(connectionString, values);
    }
}
