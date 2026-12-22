using System.Net;
using System.Text.Json;
using Murmli.Backend.Api.Credits;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Credits;

public class CreditEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string CreditsPath = "/v1/credits";

    private const string PriceName = "RefineShoppingListItemPrice";

    private static readonly DateTimeOffset ExpiryDate = new(2026, 1, 11, 0, 0, 0, TimeSpan.Zero);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task GetCredits_StartingCredits_ReturnsBalanceWithLotAndPrice()
    {
        await using var api = await StartApiAsync(startingCredits: 30);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        Assert.Equal(
            """{"balance":30,"origin":"own","lots":[{"remaining":30,"expiresAt":null}],"prices":[{"actionKind":"refineShoppingListItem","price":3}]}""",
            await ReadBodyAsync(device, CreditsPath)
        );
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task CreditEndpoints_AccountWithoutCredits_ReturnZero(bool hasBalanceRow)
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        if (!hasBalanceRow)
        {
            await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(device.AccountId);
        }

        var credits = await GetCreditsAsync(device);

        Assert.Equal(0, credits.Balance);
        Assert.Empty(credits.Lots);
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
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "unlimited", 40);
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
    }

    [Fact]
    public async Task GetCredits_LotReachesItsExpiryDate_NoLongerCounts()
    {
        await using var api = await StartApiAsync(startingCredits: 5);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await CreditSteps.GrantAsync(api, device.AccountId, "quota", 10, ExpiryDate);
        api.TimeProvider.SetUtcNow(ExpiryDate.AddMilliseconds(-1));
        var creditsBefore = await GetCreditsAsync(device);
        api.TimeProvider.SetUtcNow(ExpiryDate);

        var credits = await GetCreditsAsync(device);

        Assert.Equal((15, 5), (creditsBefore.Balance, credits.Balance));
        Assert.Equal([new CreditLotResponse(5, null)], credits.Lots);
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
    public async Task CreditEndpoints_WithoutAccount_ReturnAccountGone(string path)
    {
        await using var api = await StartApiAsync();

        using var response = await SyncTestDevice.WithoutAccount(api).SendAuthorizedAsync(HttpMethod.Get, path);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
    }

    [Theory]
    [InlineData(CreditsPath)]
    public async Task CreditEndpoints_WithoutToken_ReturnUnauthorized(string path)
    {
        await using var api = await StartApiAsync();

        using var response = await api.HttpClient.GetAsync(path, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory]
    [InlineData(CreditsPath)]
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

    private Task<ApiHost> StartApiAsync(int startingCredits = 0, params (string Key, string? Value)[] configuration)
    {
        var values = configuration.ToDictionary();
        values["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{startingCredits}},"{{PriceName}}":3}""");
        return ApiHost.StartAsync(connectionString, values);
    }
}
