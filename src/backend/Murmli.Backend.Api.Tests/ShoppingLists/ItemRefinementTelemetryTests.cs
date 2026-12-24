using System.Diagnostics;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.ShoppingLists;

[Collection<TelemetryCollection>]
public class ItemRefinementTelemetryTests(PostgresFixture postgres)
{
    [Fact]
    public async Task RunAsync_NothingDue_LeavesNoTelemetry()
    {
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        ActivityTraceId refinementTraceId;
        ActivityTraceId pollTraceId;
        await using (var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), activities: activities, logRecords: logRecords))
        {
            await ItemRefinementSteps.CreateRawItemAsync(api);
            api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy")));
            refinementTraceId = await RunInOwnTraceAsync(api);

            pollTraceId = await RunInOwnTraceAsync(api);
        }

        Assert.DoesNotContain(activities, activity => activity.TraceId == pollTraceId);
        Assert.DoesNotContain(logRecords, logRecord => logRecord.TraceId == pollTraceId);
        Assert.Contains(activities, activity => activity.TraceId == refinementTraceId);
        Assert.Contains(logRecords, logRecord => logRecord.TraceId == refinementTraceId);
    }

    [Fact]
    public async Task RunAsync_ItemRefined_NamesItemButNotUserInSpanAndLog()
    {
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        SyncTestDevice device;
        Guid listId;
        Guid itemId;
        await using (var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), activities: activities, logRecords: logRecords))
        {
            (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
            api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy")));

            await ItemRefinementSteps.RunAsync(api);
        }

        var span = Assert.Single(activities, activity => activity.Source.Name == "Murmli.Backend.Ai");
        Assert.Equal("refineShoppingListItem", span.DisplayName);
        Assert.Equal((listId.ToString(), itemId.ToString()), (span.GetTagItem("ScopeId"), span.GetTagItem("RecordId")));
        var completed = Assert.Single(logRecords, logRecord => logRecord.EventId.Id == 5002);
        var attributes = completed.Attributes!.ToDictionary();
        Assert.Equal((listId, itemId, 1, "applied"), (attributes["ScopeId"], attributes["RecordId"], attributes["ArticleCount"], attributes["Status"]));
        Assert.DoesNotContain(device.AccountId.ToString(), TestTelemetry.Describe(span) + TestTelemetry.Describe(completed), StringComparison.Ordinal);
    }

    [Fact]
    public async Task RunAsync_Answered_RecordsTokensByActionKind()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), metricSnapshots: metricSnapshots);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithOutage();
        await ItemRefinementSteps.RunAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(30));
        api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy")));
        await ItemRefinementSteps.RunAsync(api);
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        api.AiProvider.Answer = (_, _) => Task.FromResult(AiProviderHttpMessageHandler.CreateText("", "refusal"));
        await ItemRefinementSteps.RunAsync(api);

        api.FlushMetrics();

        Assert.Equal(
            new Dictionary<string, double>
            {
                ["refineShoppingListItem|answered|input"] = 3,
                ["refineShoppingListItem|answered|output"] = 2,
                ["refineShoppingListItem|unusable|input"] = 3,
                ["refineShoppingListItem|unusable|output"] = 2,
            },
            TestMetrics.HistogramSumByTags(metricSnapshots, "murmli.ai.tokens", "murmli.ai.action.kind", "murmli.ai.answer.outcome", "murmli.ai.token.type")
        );
    }

    private static async Task<ActivityTraceId> RunInOwnTraceAsync(ApiHost api)
    {
        // An unsampled parent would drop every span and hide what an idle poll records
        using var parent = new Activity("test run") { ActivityTraceFlags = ActivityTraceFlags.Recorded }.Start();
        await ItemRefinementSteps.RunAsync(api);
        return parent.TraceId;
    }
}
