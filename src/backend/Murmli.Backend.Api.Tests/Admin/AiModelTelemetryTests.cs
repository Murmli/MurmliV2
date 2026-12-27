using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AiModelTelemetryTests(PostgresFixture postgres)
{
    private const string AiProviderSource = "com.anthropic.sdk.csharp";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ChangeModel_AcceptedAndRefusedModels_RecordsEntryAndAnswersOnlyInAiSpansAndNoTokens(bool recordSensitiveData)
    {
        const string marker = "918273645";
        string[] contents = ["3 Bananen", marker];
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var answers = new List<string>();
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
            var articles = ItemRefinementSteps.CreateArticles(($"Bananen {marker}", 3, "piece", "fruits"));
            Assert.Equal(HttpStatusCode.BadRequest, await ChangeAsync(() => AiProviderHttpMessageHandler.CreateError(404, "not_found_error", marker)));
            Assert.Equal(HttpStatusCode.BadRequest, await ChangeAsync(() => AiProviderHttpMessageHandler.CreateText(articles, "max_tokens")));
            Assert.Equal(HttpStatusCode.BadRequest, await ChangeAsync(() => AiProviderHttpMessageHandler.CreateText(marker)));
            Assert.Equal(HttpStatusCode.BadGateway, await ChangeAsync(() => throw new InvalidOperationException(marker)));
            Assert.Equal(HttpStatusCode.OK, await ChangeAsync(() => AiProviderHttpMessageHandler.CreateText(articles)));
            api.FlushMetrics();

            async Task<HttpStatusCode> ChangeAsync(Func<HttpResponseMessage> createAnswer)
            {
                api.AiProvider.Answer = (_, _) => Task.FromResult(createAnswer());
                using var response = await admin.ChangeModelAsync("new-test-model", ApiHost.AiProviderModel);
                answers.Add($"{response} {await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)}");
                return response.StatusCode;
            }
        }

        var aiSpans = activities.Where(activity => activity.Source.Name == AiProviderSource).Select(TestTelemetry.Describe).ToList();
        Assert.Equal(5, aiSpans.Count);
        Assert.All(contents, content => Assert.Equal(recordSensitiveData, aiSpans.Any(span => span.Contains(content, StringComparison.Ordinal))));
        Assert.All(activities.Where(activity => activity.Source.Name != AiProviderSource).Select(TestTelemetry.Describe), AssertCarriesNoContent);
        Assert.All(logRecords.Select(TestTelemetry.Describe), AssertCarriesNoContent);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoContent);
        Assert.All(answers, AssertCarriesNoContent);
        Assert.Equal(
            ["AiAnswerUnusable", "AiCallFailed", "AiCallRejected"],
            logRecords.Select(logRecord => logRecord.EventId.Name).Where(name => name?.StartsWith("Ai", StringComparison.Ordinal) == true).Order()
        );
        Assert.DoesNotContain(metricSnapshots, snapshot => snapshot.Name == "murmli.ai.tokens" && snapshot.MetricPoints.Count > 0);
        var administration = new DatabaseAdministration(connectionString);
        foreach (var content in contents)
        {
            Assert.Empty(await administration.FindTablesContainingAsync(content));
        }

        void AssertCarriesNoContent(string text) =>
            Assert.All(contents, content => Assert.DoesNotContain(content, text, StringComparison.Ordinal));
    }
}
