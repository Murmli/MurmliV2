using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Billing;

[Collection<TelemetryCollection>]
public class CreditLedgerTelemetryTests(PostgresFixture postgres)
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    private const string BookingsMetric = "murmli.billing.bookings";

    private const string BookingKindTag = "murmli.billing.booking.kind";

    private const string BookingOriginTag = "murmli.billing.booking.origin";

    [Fact]
    public async Task Book_OperationsOfEachKind_CountsCommittedBookingsByKind()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await StartApiAsync(startingCredits: 0, metricSnapshots: metricSnapshots);
        var accountId = await api.GetMeAsync(AuthUserId);
        var expiryDate = api.TimeProvider.GetUtcNow().AddDays(1);
        await CreditSteps.DebitAsync(api, accountId, "debit-1", 5);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, expiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-1", 10, expiryDate);
        await CreditSteps.GrantAsync(api, accountId, "grant-2", 20);
        await CreditSteps.DebitAsync(api, accountId, "debit-2", 5);
        await CreditSteps.DebitAsync(api, accountId, "debit-2", 5);
        await CreditSteps.ReverseAsync(api, accountId, "debit-2");
        await CreditSteps.ReverseAsync(api, accountId, "debit-2");
        await CreditSteps.CorrectAsync(api, accountId, "credit", 5);
        await CreditSteps.CorrectAsync(api, accountId, "credit", 5);
        await CreditSteps.CorrectAsync(api, accountId, "deduction", -5);
        await CreditSteps.CorrectAsync(api, accountId, "too much", -500);
        api.TimeProvider.SetUtcNow(expiryDate);
        await CreditSteps.GetBalanceAsync(api, accountId);
        await CreditSteps.GetBalanceAsync(api, accountId);
        await CreditSteps.RefundAsync(api, accountId, "grant-2");
        await CreditSteps.RefundAsync(api, accountId, "grant-2");

        api.FlushMetrics();

        Assert.Equal(
            new Dictionary<string, long>
            {
                ["quota|own"] = 2,
                ["debit|own"] = 1,
                ["reversal|own"] = 1,
                ["correction|own"] = 2,
                ["expiry|own"] = 2,
            },
            TestMetrics.SumByTags(metricSnapshots, BookingsMetric, BookingKindTag, BookingOriginTag)
        );
    }

    [Fact]
    public async Task Book_OrdersOfAMember_CountsThemWithTheOriginPayer()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await StartApiAsync(startingCredits: 3, metricSnapshots: metricSnapshots);
        var payer = await SharedSubscriptionSteps.SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await SharedSubscriptionSteps.AddMemberAsync(payer, member);
        await CreditSteps.DebitAsync(api, payer.AccountId, "order", 1);
        await CreditSteps.DebitAsync(api, member.AccountId, "kept", 1);
        await CreditSteps.DebitAsync(api, member.AccountId, "reversed", 1);
        await CreditSteps.DebitAsync(api, member.AccountId, "reversed after the deletion", 1);
        await CreditSteps.ReverseAsync(api, member.AccountId, "reversed");
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(member.AuthUserId));
        await CreditSteps.ReverseAsync(api, member.AccountId, "reversed after the deletion");

        api.FlushMetrics();

        Assert.Equal(
            new Dictionary<string, long>
            {
                ["startingCredits|own"] = 2,
                ["quota|own"] = 1,
                ["expiry|own"] = 2,
                ["debit|own"] = 1,
                ["debit|payer"] = 3,
                ["reversal|payer"] = 2,
            },
            TestMetrics.SumByTags(metricSnapshots, BookingsMetric, BookingKindTag, BookingOriginTag)
        );
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Book_AnyOperation_WritesAmountsAndKindOnlyToSensitiveSqlParameters(bool recordSensitiveData)
    {
        const int startingCredits = 918273;
        const int firstGrant = 1827364501;
        const int secondGrant = 201020103;
        const int debit = 1737281905;
        const int price = 640517;
        const int credit = 5550123;
        const int deduction = 4440321;
        const string reason = "reason in no telemetry";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        await using (var api = await StartApiAsync(startingCredits, price, recordSensitiveData, activities, logRecords, metricSnapshots))
        {
            var device = await SyncTestDevice.SignInAsync(api, AuthUserId, firstSync: false);
            var accountId = device.AccountId;
            var expiryDate = api.TimeProvider.GetUtcNow().AddDays(1);
            await CreditSteps.GrantAsync(api, accountId, "grant-1", firstGrant, expiryDate);
            await CreditSteps.GrantAsync(api, accountId, "grant-2", secondGrant);
            await CreditSteps.DebitAsync(api, accountId, "debit", debit);
            api.TimeProvider.SetUtcNow(expiryDate);
            var credits = await ReadBodyAsync(device, "/v1/credits");
            Assert.All([$"{startingCredits + secondGrant}", $"{price}"], value => Assert.Contains(value, credits, StringComparison.Ordinal));
            Assert.Contains($"{-debit}", await ReadBodyAsync(device, "/v1/credits/bookings"), StringComparison.Ordinal);
            await CreditSteps.CorrectAsync(api, accountId, "credit", credit, reason);
            await CreditSteps.CorrectAsync(api, accountId, "deduction", -deduction, reason);
            Assert.Equal(
                startingCredits + secondGrant + credit - deduction,
                Assert.Single(await CreditSteps.GetBalancesAsync(api, accountId)).Balance
            );
            Assert.All(await CreditSteps.GetCorrectionsAsync(api, accountId), correction => Assert.Equal(reason, correction.Reason));
            await CreditSteps.RefundAsync(api, accountId, "grant-2");
            await CreditSteps.ReverseAsync(api, accountId, "debit");
            await Assert.ThrowsAsync<ArgumentOutOfRangeException>(() => CreditSteps.DebitAsync(api, accountId, "invalid", -debit));
            api.FlushMetrics();
        }

        string[] sensitiveValues =
        [
            $"{startingCredits}",
            $"{firstGrant}",
            $"{secondGrant}",
            $"{debit}",
            $"{price}",
            $"{firstGrant - debit}",
            $"{startingCredits + firstGrant + secondGrant - debit}",
            $"{startingCredits + secondGrant}",
            $"{credit}",
            $"{deduction}",
            $"{startingCredits + secondGrant + credit - deduction}",
            reason,
            CreditBookingKind.StartingCredits.Key,
            CreditBookingKind.Quota.Key,
            CreditExpiryCause.StoreRefund.Key,
            CreditBookingKind.Reversal.Key,
            CreditActionKind.RefineShoppingListItem.Key,
        ];
        Assert.Contains(activities, activity => activity.GetTagItem("db.query.text") is string statement && statement.Contains("billing.bookings"));
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoSensitiveValue);
        Assert.All(
            logRecords.Where(logRecord => logRecord.CategoryName != DatabaseCommandCategory).Select(TestTelemetry.Describe),
            AssertCarriesNoSensitiveValue
        );
        var commandLogs = logRecords.Where(logRecord => logRecord.CategoryName == DatabaseCommandCategory).Select(TestTelemetry.Describe).ToList();
        Assert.Contains(commandLogs, commandLog => commandLog.Contains("INSERT INTO billing.bookings"));
        if (recordSensitiveData)
        {
            Assert.All([$"{firstGrant}", reason], value => Assert.Contains(commandLogs, commandLog => commandLog.Contains(value)));
        }
        else
        {
            Assert.All(commandLogs, AssertCarriesNoSensitiveValue);
        }

        void AssertCarriesNoSensitiveValue(string text) =>
            Assert.All(sensitiveValues, value => Assert.DoesNotContain(value, text, StringComparison.Ordinal));
    }

    [Fact]
    public async Task GetMe_NewAccounts_CountsStartingCreditsOncePerAccount()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await StartApiAsync(startingCredits: 30, metricSnapshots: metricSnapshots);
        await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => api.GetMeAsync(AuthUserId)));
        await api.GetMeAsync("AuthUser0000000000000000000002");

        api.FlushMetrics();

        Assert.Equal(
            new Dictionary<string, long> { ["startingCredits|own"] = 2 },
            TestMetrics.SumByTags(metricSnapshots, BookingsMetric, BookingKindTag, BookingOriginTag)
        );
    }

    private static async Task<string> ReadBodyAsync(SyncTestDevice device, string path)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, path);
        return await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
    }

    private Task<ApiHost> StartApiAsync(
        int startingCredits,
        int price = 1,
        bool recordSensitiveData = false,
        List<Activity>? activities = null,
        List<LogRecord>? logRecords = null,
        List<MetricSnapshot>? metricSnapshots = null
    ) =>
        ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?>
            {
                ["Billing:Defaults"] = BillingDefaultsJson.With(
                    $$"""{"StartingCredits":{{startingCredits}},"RefineShoppingListItemPrice":{{price}}}"""
                ),
                ["Telemetry:RecordSensitiveData"] = recordSensitiveData ? "true" : "false",
            },
            activities: activities,
            logRecords: logRecords,
            metricSnapshots: metricSnapshots
        );
}
