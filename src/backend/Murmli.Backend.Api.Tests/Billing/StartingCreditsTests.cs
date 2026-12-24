using System.Net;
using System.Net.Http.Headers;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data.Billing;
using Npgsql;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Billing;

public class StartingCreditsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string OtherAuthUserId = "AuthUser0000000000000000000002";

    private const int StartingCredits = 918273;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task GetMe_NewAccount_BooksStartingCreditsOnce()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await api.GetMeAsync(AuthUserId);

        Assert.Equal(StartingCredits, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        var lot = Assert.Single(credits.Lots);
        Assert.Equal(
            (CreditBookingKind.StartingCredits, StartingCredits, (DateTimeOffset?)null, api.TimeProvider.GetUtcNow()),
            (lot.Kind, lot.Remaining, lot.ExpiresAt, lot.CreatedAt)
        );
        var booking = Assert.Single(credits.Bookings);
        Assert.Equal(
            (CreditBookingKind.StartingCredits, StartingCredits, api.TimeProvider.GetUtcNow()),
            (booking.Kind, booking.Amount, booking.BookedAt)
        );
    }

    [Fact]
    public async Task GetMe_ConcurrentFirstRequests_BookStartingCreditsOnce()
    {
        await using var api = await StartApiAsync();

        var accountIds = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => api.GetMeAsync(AuthUserId)));

        var accountId = Assert.Single(accountIds.Distinct());
        Assert.Equal([(StartingCredits, StartingCredits)], (await CreditQueries.ReadAsync(api, accountId)).Rests);
        Assert.Equal(1, await api.QueryDatabaseAsync(context => context.Set<CreditBooking>().CountAsync(TestContext.Current.CancellationToken)));
    }

    [Fact]
    public async Task GetMe_AmountChangedLater_AppliesToNewAccountsOnly()
    {
        Guid accountId;
        await using (var api = await StartApiAsync())
        {
            accountId = await api.GetMeAsync(AuthUserId);
        }

        await new DatabaseAdministration(connectionString).ChangeBillingSettingAsync(BillingSettings.StartingCredits.Name, "4712");
        await using var restartedApi = await StartApiAsync();
        await restartedApi.GetMeAsync(AuthUserId);
        var newAccountId = await restartedApi.GetMeAsync(OtherAuthUserId);

        Assert.Equal(StartingCredits, await CreditSteps.GetBalanceAsync(restartedApi, accountId));
        Assert.Equal(4712, await CreditSteps.GetBalanceAsync(restartedApi, newAccountId));
    }

    [Fact]
    public async Task GetMe_AmountIsZero_CreatesBalanceWithoutBooking()
    {
        await using var api = await StartApiAsync(startingCredits: 0);

        var accountId = await api.GetMeAsync(AuthUserId);

        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(1, credits.BalanceRowCount);
        Assert.Empty(credits.Lots);
        Assert.Empty(credits.Bookings);
    }

    [Fact]
    public async Task GetMe_ExistingAccountWithoutBalance_BooksNoStartingCredits()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(accountId);

        await api.GetMeAsync(AuthUserId);

        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, accountId));
        Assert.Empty((await CreditQueries.ReadAsync(api, accountId)).Bookings);
    }

    [Fact]
    public async Task GetMe_BookingFails_CreatesNoAccountAndLogsNoAmount()
    {
        var logRecords = new List<LogRecord>();
        await using (var api = await StartApiAsync(logRecords: logRecords))
        {
            await new DatabaseAdministration(connectionString).FailWritesAsync("billing.bookings", "INSERT", "true", PostgresErrorCodes.UniqueViolation);
            using var request = new HttpRequestMessage(HttpMethod.Get, "/v1/users/me");
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(AuthUserId));

            using var response = await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);

            Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
            Assert.Equal(0, await api.QueryDatabaseAsync(context => context.Users.CountAsync(TestContext.Current.CancellationToken)));
        }

        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.All(logRecords, logRecord => Assert.DoesNotContain($"{StartingCredits}", TestTelemetry.Describe(logRecord)));
    }

    [Fact]
    public async Task DeleteMe_BalanceBelowZero_RemovesCreditsOfThisAccountOnly()
    {
        await using var api = await StartApiAsync();
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        await CreditSteps.GrantAsync(api, accountId, "grant", 10, api.TimeProvider.GetUtcNow().AddDays(1));
        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, accountId, "debit", StartingCredits + 15));
        Assert.Equal(-5, await CreditSteps.GetBalanceAsync(api, accountId));

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));

        var credits = await CreditQueries.ReadAsync(api, accountId);
        Assert.Equal(0, credits.BalanceRowCount);
        Assert.Empty(credits.Lots);
        Assert.Empty(credits.Bookings);
        Assert.Equal(StartingCredits, await CreditSteps.GetBalanceAsync(api, otherAccountId));
        Assert.Equal(1, await api.QueryDatabaseAsync(context => context.Set<CreditBookingLot>().CountAsync(TestContext.Current.CancellationToken)));
    }

    private Task<ApiHost> StartApiAsync(int startingCredits = StartingCredits, ICollection<LogRecord>? logRecords = null) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{startingCredits}}}""") },
            logRecords: logRecords
        );
}
