using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AiUsageTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    private const string Query = "FROM ai.usages";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task GetUsage_PeriodWithUsage_WritesResultsToNoLogSpanOrMetric(bool recordSensitiveData)
    {
        const string model = "model-918273645";
        const string actionKind = "action546372819";
        const long firstInputTokens = 918273645;
        const long secondInputTokens = 201020103;
        const long firstOutputTokens = 640517283;
        const long secondOutputTokens = 173728190;
        string[] results =
        [
            model,
            actionKind,
            $"{firstInputTokens}",
            $"{firstOutputTokens}",
            $"{secondInputTokens}",
            $"{secondOutputTokens}",
            $"{firstInputTokens + secondInputTokens}",
            $"{firstOutputTokens + secondOutputTokens}",
        ];
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        var administration = new DatabaseAdministration(connectionString);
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
            var now = api.TimeProvider.GetUtcNow();
            await administration.AddAiUsageAsync(now.AddDays(-1), model, actionKind, firstInputTokens, firstOutputTokens);
            await administration.AddAiUsageAsync(now, model, actionKind, secondInputTokens, secondOutputTokens);

            using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, "/v1/admin/ai/usage");

            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
            var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
            Assert.All(results, result => Assert.Contains(result, body, StringComparison.Ordinal));
            api.FlushMetrics();
        }

        Assert.Contains(activities, activity => activity.GetTagItem("db.query.text") is string statement && statement.Contains(Query));
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoResult);
        Assert.Contains(logRecords, logRecord => logRecord.CategoryName == DatabaseCommandCategory && TestTelemetry.Describe(logRecord).Contains(Query));
        Assert.All(logRecords.Select(TestTelemetry.Describe), AssertCarriesNoResult);
        Assert.NotEmpty(metricSnapshots);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoResult);

        void AssertCarriesNoResult(string text) => Assert.All(results, result => Assert.DoesNotContain(result, text, StringComparison.Ordinal));
    }
}
