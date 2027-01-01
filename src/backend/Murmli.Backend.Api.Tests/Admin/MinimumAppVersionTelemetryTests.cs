using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class MinimumAppVersionTelemetryTests(PostgresFixture postgres)
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ChangeMinimumVersion_StoredRefusedAndFailed_LogsOnlyTheStoredChangesWithoutReasonAndName(bool recordSensitiveData)
    {
        const string reason = "sentinel reason 4711";
        const string name = "Sentinel Nightingale";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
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
            await admin.ChangeMinimumVersionAsync("1.4.0", null, reason: reason).SucceedAsync();
            await admin
                .ChangeMinimumVersionAsync("1.4.0", null, reason: reason)
                .FailAsync(HttpStatusCode.Conflict, TestProblemTypes.MinimumAppVersionChanged);
            await admin.ChangeMinimumVersionAsync(null, "1.4.0", reason: reason).SucceedAsync();
            await new DatabaseAdministration(connectionString).FailWritesAsync(
                "app.minimum_version_changes",
                "INSERT",
                "true",
                PostgresErrorCodes.RaiseException
            );
            using (var response = await admin.ChangeMinimumVersionAsync("1.5.0", null, reason: reason))
            {
                Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
            }

            Assert.All(
                (await admin.ReadMinimumVersionsAsync()).Platforms.SelectMany(minimum => minimum.Changes),
                change => Assert.Equal((reason, name), (change.Reason, change.ChangedBy))
            );
            api.FlushMetrics();
        }

        Assert.Equal(
            [("ios", null, "1.4.0"), ("ios", "1.4.0", null)],
            logRecords
                .Where(logRecord => logRecord.EventId.Id == 2019)
                .Select(logRecord => logRecord.Attributes!.ToDictionary())
                .Select(attributes =>
                    ((string?)attributes["AppPlatform"], (string?)attributes["OldMinimumVersion"], (string?)attributes["NewMinimumVersion"])
                )
        );
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.Equal(recordSensitiveData, logRecords.Any(logRecord => TestTelemetry.Describe(logRecord).Contains(reason, StringComparison.Ordinal)));
        TestTelemetry.AssertCarriesNone([reason, name], activities, metricSnapshots, logRecords, recordSensitiveData);
    }

    [Fact]
    public async Task GetSupport_StoredMinimumUnreadable_LogsEveryFailedAttemptOnce()
    {
        var logRecords = new List<LogRecord>();
        await using (var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords))
        {
            await new DatabaseAdministration(connectionString).SetMinimumAppVersionAsync("ios", "1.4");
            await AskAsync(api);
            await AskAsync(api);
            api.TimeProvider.Advance(TimeSpan.FromSeconds(10));
            await AskAsync(api);
        }

        Assert.Equal(2, logRecords.Count(logRecord => logRecord is { EventId.Id: 2018, LogLevel: Microsoft.Extensions.Logging.LogLevel.Warning }));

        static Task AskAsync(ApiHost api) =>
            api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, "1.9.0")
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
    }
}
