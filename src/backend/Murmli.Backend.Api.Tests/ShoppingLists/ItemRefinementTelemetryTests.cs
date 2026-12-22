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
        await using var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), activities: activities, logRecords: logRecords);
        await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy")));
        var recordedBeforeRefinement = (activities.Count, logRecords.Count);
        await ItemRefinementSteps.RunAsync(api);
        var recordedBeforePoll = (activities.Count, logRecords.Count);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(recordedBeforePoll, (activities.Count, logRecords.Count));
        Assert.True(recordedBeforePoll.Item1 > recordedBeforeRefinement.Item1 && recordedBeforePoll.Item2 > recordedBeforeRefinement.Item2);
    }

    [Fact]
    public async Task RunAsync_ItemRefined_NamesItemButNotUserInSpanAndLog()
    {
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), activities: activities, logRecords: logRecords);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy")));

        await ItemRefinementSteps.RunAsync(api);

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
}
