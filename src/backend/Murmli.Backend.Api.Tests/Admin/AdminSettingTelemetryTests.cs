using System.Diagnostics;
using System.Net;
using System.Text;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AdminSettingTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    private const string SettingName = "RenewalTolerance";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ChangeSetting_StoredRejectedAndConflictingChanges_WritesValuesOnlyToSensitiveSqlParameters(bool recordSensitiveData)
    {
        const string initial = "1.11:12:13";
        const string stored = "2.21:22:23";
        const string outdated = "3.01:02:03";
        const string conflicting = "4.14:15:16";
        const string manual = "5.05:04:03";
        const string failing = "6.16:17:18";
        const string outOfRange = "9.08:07:06";
        const string wrongKind = "many918273645";
        const string number = "546372819";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        var administration = new DatabaseAdministration(connectionString);
        await using (
            var api = await ApiHost.StartAsync(
                connectionString,
                new Dictionary<string, string?>
                {
                    ["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"{{SettingName}}":"{{initial}}"}"""),
                    ["Telemetry:RecordSensitiveData"] = recordSensitiveData ? "true" : "false",
                },
                activities: activities,
                logRecords: logRecords,
                metricSnapshots: metricSnapshots
            )
        )
        {
            var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
            await AssertAnswerAsync(admin.ChangeSettingAsync(SettingName, stored, initial), HttpStatusCode.OK);
            await AssertAnswerAsync(admin.ChangeSettingAsync(SettingName, conflicting, outdated), HttpStatusCode.Conflict);
            await AssertAnswerAsync(admin.ChangeSettingAsync(SettingName, outOfRange, stored), HttpStatusCode.BadRequest);
            await AssertAnswerAsync(admin.ChangeSettingAsync(SettingName, wrongKind, stored), HttpStatusCode.BadRequest);
            await AssertAnswerAsync(
                admin.PutSettingAsync(SettingName, new StringContent($$"""{"value":{{number}}}""", Encoding.UTF8, "application/json")),
                HttpStatusCode.BadRequest
            );
            await using (var manualChange = await administration.BeginBillingSettingChangeAsync(SettingName, manual))
            {
                var change = admin.ChangeSettingAsync(SettingName, conflicting, stored);
                await administration.WaitForLockWaitersAsync(1);
                await manualChange.CommitAsync();
                await AssertAnswerAsync(change, HttpStatusCode.Conflict);
            }

            await administration.RemoveBillingSettingAsync(SettingName);
            await using (var manualInsert = await administration.BeginBillingSettingInsertAsync(SettingName, manual))
            {
                var change = admin.ChangeSettingAsync(SettingName, conflicting, expectedValue: null);
                await administration.WaitForLockWaitersAsync(1);
                await manualInsert.CommitAsync();
                await AssertAnswerAsync(change, HttpStatusCode.Conflict);
            }

            await administration.FailWritesAsync("billing.settings", "UPDATE", "true", PostgresErrorCodes.RaiseException);
            await AssertAnswerAsync(admin.ChangeSettingAsync(SettingName, failing, manual), HttpStatusCode.InternalServerError);
            Assert.Equal(manual, Assert.Single((await admin.ReadSettingsAsync()).Settings, setting => setting.Name == SettingName).Value);
            var recorded = Assert.Single(await admin.ReadSettingChangesAsync(SettingName));
            Assert.Equal((initial, stored), (recorded.OldValue, recorded.NewValue));
            api.FlushMetrics();
        }

        string[] sensitiveValues = [initial, stored, outdated, conflicting, manual, failing, outOfRange, wrongKind, number];
        Assert.Contains(
            activities,
            activity => activity.GetTagItem("db.query.text") is string statement && statement.Contains("billing.setting_changes")
        );
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoSensitiveValue);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoSensitiveValue);
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.All(
            logRecords.Where(logRecord => logRecord.CategoryName != DatabaseCommandCategory).Select(TestTelemetry.Describe),
            AssertCarriesNoSensitiveValue
        );
        var commandLogs = logRecords.Where(logRecord => logRecord.CategoryName == DatabaseCommandCategory).Select(TestTelemetry.Describe).ToList();
        Assert.Contains(commandLogs, commandLog => commandLog.Contains("INSERT INTO billing.setting_changes"));
        if (recordSensitiveData)
        {
            Assert.Contains(commandLogs, commandLog => commandLog.Contains(stored));
        }
        else
        {
            Assert.All(commandLogs, AssertCarriesNoSensitiveValue);
        }

        void AssertCarriesNoSensitiveValue(string text) =>
            Assert.All(sensitiveValues, value => Assert.DoesNotContain(value, text, StringComparison.Ordinal));
    }

    private static async Task AssertAnswerAsync(Task<HttpResponseMessage> request, HttpStatusCode expected)
    {
        using var response = await request;
        Assert.Equal(expected, response.StatusCode);
    }
}
