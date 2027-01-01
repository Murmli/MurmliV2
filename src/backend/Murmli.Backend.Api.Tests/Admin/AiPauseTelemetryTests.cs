using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AiPauseTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ChangePause_StoredRefusedAndFailed_LogsOnlyTheStoredChangesWithoutReasonAndName(bool recordSensitiveData)
    {
        const string reason = "sentinel reason 4711";
        const string name = "Sentinel Nightingale";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        await using (
            var api = await ApiHost.StartAsync(
                connectionString,
                new Dictionary<string, string?> { ["Telemetry:RecordSensitiveData"] = recordSensitiveData ? "true" : "false" },
                activities: activities,
                logRecords: logRecords,
                metricSnapshots: metricSnapshots
            )
        )
        {
            var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
            await admin.SetDisplayNameAsync(name).SucceedAsync();
            await admin.ChangeAiPauseAsync(isPaused: true, reason).SucceedAsync();
            await admin.ChangeAiPauseAsync(isPaused: true, reason).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AiPauseChanged);
            await admin.ChangeAiPauseAsync(isPaused: false, reason).SucceedAsync();
            await new DatabaseAdministration(connectionString).FailWritesAsync(
                "ai.pause_changes",
                "INSERT",
                "true",
                PostgresErrorCodes.RaiseException
            );
            using (var response = await admin.ChangeAiPauseAsync(isPaused: true, reason))
            {
                Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
            }

            Assert.All((await admin.ReadAiPauseAsync()).Changes, change => Assert.Equal((reason, name), (change.Reason, change.ChangedBy)));
            api.FlushMetrics();
        }

        Assert.Equal(
            [true, false],
            logRecords.Where(logRecord => logRecord.EventId.Id == 5017).Select(logRecord => logRecord.Attributes!.ToDictionary()["IsPaused"])
        );
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoSentinel);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoSentinel);
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.Equal(recordSensitiveData, logRecords.Any(logRecord => TestTelemetry.Describe(logRecord).Contains(reason, StringComparison.Ordinal)));
        // Name and reason stand only in the parameters of the statements that write them
        Assert.All(
            logRecords
                .Where(logRecord => !recordSensitiveData || logRecord.CategoryName != DatabaseCommandCategory)
                .Select(TestTelemetry.Describe),
            AssertCarriesNoSentinel
        );

        void AssertCarriesNoSentinel(string text) =>
            Assert.All([reason, name], sentinel => Assert.DoesNotContain(sentinel, text, StringComparison.Ordinal));
    }
}
