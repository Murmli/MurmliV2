using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AdminAccountTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task AccountEndpoints_FoundBookedRejectedAndFailed_WriteValuesOnlyToSensitiveSqlParameters(bool recordSensitiveData)
    {
        const string displayName = "Sentinel Nightingale";
        const string foundTerm = "nightin";
        const string missedTerm = "Woodpecker";
        const string rejectedTerm = "Goldfinch far too long for a display name";
        const string bookedReason = "reason Kingfisher";
        const string uncoveredReason = "reason Blackbird";
        const string failingReason = "reason Sparrowhawk";
        const string rejectedReason = "reason Oystercatcher";
        const string textAmount = "Chaffinch";
        const string product = "prodWagtail";
        const int startingCredits = 554637;
        const int credit = 918273;
        const int deduction = 827364;
        const int uncovered = 736455;
        const int failing = 263544;
        const long notAllowed = 5463728191;
        const int quota = 645372;
        const int balance = startingCredits + credit - deduction;
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        Guid accountId;
        await using (
            var api = await ApiHost.StartAsync(
                connectionString,
                new Dictionary<string, string?>
                {
                    ["Billing:Defaults"] = BillingDefaultsJson.With(
                        $$"""{"StartingCredits":{{startingCredits}},"SubscriptionQuota.{{product}}":{{quota}}}"""
                    ),
                    ["Telemetry:RecordSensitiveData"] = recordSensitiveData ? "true" : "false",
                },
                activities: activities,
                logRecords: logRecords,
                metricSnapshots: metricSnapshots
            )
        )
        {
            var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
            accountId = (await AdminAccountSteps.SignInAsync(api, displayName)).AccountId;
            Assert.Equal(displayName, Assert.Single((await admin.FindAccountsAsync(foundTerm)).Accounts).DisplayName);
            Assert.Empty((await admin.FindAccountsAsync(missedTerm)).Accounts);
            await AssertAnswerAsync(admin.SearchAccountsAsync(rejectedTerm), HttpStatusCode.BadRequest);
            await AssertAnswerAsync(admin.CorrectCreditsAsync(accountId, credit, bookedReason), HttpStatusCode.OK);
            await AssertAnswerAsync(admin.CorrectCreditsAsync(accountId, -deduction, bookedReason), HttpStatusCode.OK);
            await AssertAnswerAsync(admin.CorrectCreditsAsync(accountId, -uncovered, uncoveredReason), HttpStatusCode.Conflict);
            await AssertAnswerAsync(admin.CorrectCreditsAsync(accountId, notAllowed, rejectedReason), HttpStatusCode.BadRequest);
            await AssertAnswerAsync(
                admin.PostJsonAsync(
                    AdminAccountSteps.CorrectionsPath,
                    $$"""{"accountId":"{{accountId}}","reason":"{{rejectedReason}}","amount":"{{textAmount}}"}""",
                    Guid.NewGuid().ToString()
                ),
                HttpStatusCode.BadRequest
            );
            await new DatabaseAdministration(connectionString).FailWritesAsync(
                "billing.corrections",
                "INSERT",
                "true",
                PostgresErrorCodes.RaiseException
            );
            await AssertAnswerAsync(admin.CorrectCreditsAsync(accountId, failing, failingReason), HttpStatusCode.InternalServerError);
            var page = await admin.ReadAccountBookingsAsync(accountId);
            Assert.Equal(balance, page.Account.Balance);
            Assert.Equal(
                [(-deduction, bookedReason), (startingCredits, null), (credit, bookedReason)],
                page.Bookings.Select(booking => (booking.Amount, booking.Reason)).Order()
            );
            await AssertAnswerAsync(admin.GetAccountAiUsageAsync(accountId), HttpStatusCode.OK);
            Assert.Equal([bookedReason, bookedReason], (await admin.ReadChangeLogAsync()).Entries.Select(entry => entry.Reason));
            Assert.Empty((await admin.ReadChangeLogAsync(changedByAccountId: accountId)).Entries);
            Assert.Equal(admin.AccountId, Assert.Single(await admin.ReadChangeLogAuthorsAsync()).AccountId);
            var subscription = RevenueCatSteps.CreateSubscription("sub1", 0, 30);
            subscription["product_id"] = product;
            api.RevenueCat.SetSubscriptions(accountId, subscription);
            Assert.True((await admin.ReadRefreshedSubscriptionsAsync(accountId)).SubscriptionChanged);
            Assert.Equal(product, Assert.Single((await admin.ReadAccountSubscriptionsAsync(accountId)).Subscriptions).ProductId);
            api.FlushMetrics();
        }

        string[] texts =
        [
            displayName,
            foundTerm,
            missedTerm,
            rejectedTerm,
            bookedReason,
            uncoveredReason,
            failingReason,
            rejectedReason,
            textAmount,
            product,
        ];
        string[] sensitiveValues =
        [
            .. texts,
            .. new[] { startingCredits, credit, deduction, uncovered, failing, notAllowed, quota, startingCredits + credit, balance }.Select(amount =>
                $"{amount}"
            ),
        ];
        TestTelemetry.AssertNoAccountInUrls(
            activities,
            accountId,
            AdminAccountSteps.AiUsagePath,
            AdminAccountSteps.BookingsPath,
            AdminAccountSteps.CorrectionsPath,
            AdminAccountSteps.SearchPath,
            AdminAccountSteps.SubscriptionRefreshesPath,
            AdminAccountSteps.SubscriptionsPath,
            AdminChangeLogSteps.LogPath,
            AdminChangeLogSteps.AuthorsPath
        );
        Assert.Contains(
            activities,
            activity => activity.GetTagItem("db.query.text") is string statement && statement.Contains("billing.corrections")
        );
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoSensitiveValue);
        // Durations and byte counts of the runtime can contain the digits of an amount by chance
        Assert.All(
            metricSnapshots,
            snapshot => AssertCarriesNone(snapshot.MeterName.StartsWith("Murmli.") ? sensitiveValues : texts, TestTelemetry.Describe(snapshot))
        );
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.All(
            logRecords.Where(logRecord => logRecord.CategoryName != DatabaseCommandCategory).Select(TestTelemetry.Describe),
            AssertCarriesNoSensitiveValue
        );
        var commandLogs = logRecords.Where(logRecord => logRecord.CategoryName == DatabaseCommandCategory).Select(TestTelemetry.Describe).ToList();
        Assert.Contains(commandLogs, commandLog => commandLog.Contains("INSERT INTO billing.corrections"));
        if (recordSensitiveData)
        {
            Assert.All([foundTerm, bookedReason], value => Assert.Contains(commandLogs, commandLog => commandLog.Contains(value)));
        }
        else
        {
            Assert.All(commandLogs, AssertCarriesNoSensitiveValue);
        }

        void AssertCarriesNoSensitiveValue(string text) => AssertCarriesNone(sensitiveValues, text);
    }

    private static void AssertCarriesNone(string[] values, string text) =>
        Assert.All(values, value => Assert.DoesNotContain(value, text, StringComparison.Ordinal));

    private static async Task AssertAnswerAsync(Task<HttpResponseMessage> request, HttpStatusCode expected)
    {
        using var response = await request;
        Assert.Equal(expected, response.StatusCode);
    }
}
