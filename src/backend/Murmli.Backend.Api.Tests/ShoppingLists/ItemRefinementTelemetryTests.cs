using System.Diagnostics;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;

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
}
