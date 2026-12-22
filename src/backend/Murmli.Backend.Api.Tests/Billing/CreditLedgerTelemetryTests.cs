using System.Diagnostics;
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
        api.TimeProvider.SetUtcNow(expiryDate);
        await CreditSteps.GetBalanceAsync(api, accountId);
        await CreditSteps.GetBalanceAsync(api, accountId);
        await CreditSteps.ExpireAsync(api, accountId, "refund", CreditExpiryCause.StoreRefund);
        await CreditSteps.ExpireAsync(api, accountId, "refund", CreditExpiryCause.StoreRefund);

        api.FlushMetrics();

        Assert.Equal(
            new Dictionary<string, long>
            {
                ["quota"] = 2,
                ["debit"] = 1,
                ["reversal"] = 1,
                ["expiry"] = 2,
            },
            TestMetrics.SumByTags(metricSnapshots, BookingsMetric, BookingKindTag)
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
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        await using (var api = await StartApiAsync(startingCredits, recordSensitiveData, activities, logRecords, metricSnapshots))
        {
            var accountId = await api.GetMeAsync(AuthUserId);
            var expiryDate = api.TimeProvider.GetUtcNow().AddDays(1);
            await CreditSteps.GrantAsync(api, accountId, "grant-1", firstGrant, expiryDate);
            await CreditSteps.GrantAsync(api, accountId, "grant-2", secondGrant);
            await CreditSteps.DebitAsync(api, accountId, "debit", debit);
            api.TimeProvider.SetUtcNow(expiryDate);
            Assert.Equal(startingCredits + secondGrant, await CreditSteps.GetBalanceAsync(api, accountId));
            await CreditSteps.ExpireAsync(api, accountId, "refund", CreditExpiryCause.StoreRefund);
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
            $"{firstGrant - debit}",
            $"{startingCredits + firstGrant + secondGrant - debit}",
            $"{startingCredits + secondGrant}",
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
            Assert.Contains(commandLogs, commandLog => commandLog.Contains($"{firstGrant}"));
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
            new Dictionary<string, long> { ["startingCredits"] = 2 },
            TestMetrics.SumByTags(metricSnapshots, BookingsMetric, BookingKindTag)
        );
    }

    private Task<ApiHost> StartApiAsync(
        int startingCredits,
        bool recordSensitiveData = false,
        List<Activity>? activities = null,
        List<LogRecord>? logRecords = null,
        List<MetricSnapshot>? metricSnapshots = null
    ) =>
        ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?>
            {
                ["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{startingCredits}}}"""),
                ["Telemetry:RecordSensitiveData"] = recordSensitiveData ? "true" : "false",
            },
            activities: activities,
            logRecords: logRecords,
            metricSnapshots: metricSnapshots
        );
}
