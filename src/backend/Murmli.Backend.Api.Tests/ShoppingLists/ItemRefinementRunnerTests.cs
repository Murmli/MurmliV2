using System.Diagnostics;
using System.Net;
using System.Text.Json;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.ShoppingLists;
using Murmli.Backend.Sync.Protocol;
using Npgsql;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.ShoppingLists;

public class ItemRefinementRunnerTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string RawText = ItemRefinementSteps.RawText;

    private const string DiskFull = "53100";

    private const string QueryCanceled = "57014";

    private static readonly string ThreeArticles = ItemRefinementSteps.CreateArticles(
        ("Bananen", 3, "piece", "fruits"),
        ("Brot", null, null, "bakery"),
        ("Tomaten", 0.5m, "kilogram", "vegetables")
    );

    private static readonly string[] ThreeNames = ["Bananen", "Brot", "Tomaten"];

    private static readonly string OneArticle = ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy"));

    private static readonly TimeSpan[] RetryDelays = [TimeSpan.FromSeconds(30), TimeSpan.FromSeconds(60), TimeSpan.FromSeconds(120)];

    private static readonly TimeSpan ClaimDuration = TimeSpan.FromMinutes(2);

    private static readonly string[] ApiKeys = ApiHost.AiProviderApiKeys.Split(',');

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task Sync_AnswerHeldBack_SecondDeviceSeesMarker()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();

        var openTransactions = await new DatabaseAdministration(connectionString).CountOpenTransactionsAsync();
        var response = await device.OtherDevice().SyncShoppingAsync();

        Assert.Equal(0, openTransactions);
        Assert.Equal([new SyncedItem(RawText, null, null, "miscellaneous", "de", AiPending: true)], GetSyncedItems(response, listId));
        Assert.False(run.IsCompleted);
        answer.Release(AiProviderHttpMessageHandler.CreateText(OneArticle));
        await run;
        Assert.Equal("Hafermilch", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)).Name);
    }

    [Fact]
    public async Task RunAsync_SeveralArticles_ReplacesEntryAndAddsItems()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var reader = device.OtherDevice();
        await reader.SyncShoppingAsync();
        api.AiProvider.AnswerWithText(ThreeArticles);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(
            [
                new SyncedItem("Bananen", 3, "piece", "fruits", "de", AiPending: false),
                new SyncedItem("Brot", null, null, "bakery", "de", AiPending: false),
                new SyncedItem("Tomaten", 0.5m, "kilogram", "vegetables", "de", AiPending: false),
            ],
            GetSyncedItems(await reader.SyncShoppingAsync(), listId)
        );
        Assert.Equal("Bananen", (await ReadItemAsync(api, itemId)).Name);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        await ItemRefinementSteps.RunAsync(api);
        Assert.Single(api.AiProvider.Requests);
    }

    [Fact]
    public async Task RunAsync_RawItem_SendsOnlyItsTextAndLanguage()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await ItemRefinementSteps.CreateRawItemAsync(api, "Käse & 2 Brötchen");
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api);

        using var body = JsonDocument.Parse(Assert.Single(api.AiProvider.Requests).Body);
        Assert.Equal(ApiHost.AiProviderModel, body.RootElement.GetProperty("model").GetString());
        Assert.Equal(
            """{"language":"de","text":"Käse & 2 Brötchen"}""",
            Assert.Single(body.RootElement.GetProperty("messages").EnumerateArray()).GetProperty("content").GetString()
        );
    }

    [Fact]
    public async Task RunAsync_UnitAndCategoryInOtherCase_WritesCatalogKeys()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles((" Mehl ", 500, "Gram", "BakingAndCooking")));

        await ItemRefinementSteps.RunAsync(api);

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal(("Mehl", "gram", "bakingAndCooking"), (item.Name, item.Unit, item.Category));
    }

    [Fact]
    public async Task RunAsync_CreatorLeftList_WritesInTheirName()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (owner, listId, ownerItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.DeleteItemAsync(api, owner, listId, ownerItemId);
        var creator = await SyncTestDevice.SignInAsync(api);
        var creatorMemberId = await SharingSteps.AddMemberAsync(api, owner, creator, listId);
        await ItemRefinementSteps.AddRawItemAsync(api, creator, listId);
        await creator.LeaveValidAsync(listId);
        api.AiProvider.AnswerWithText(ThreeArticles);

        await ItemRefinementSteps.RunAsync(api);

        var items = await ShoppingListQueries.ReadItemsAsync(api, listId);
        Assert.Equal(ThreeNames, items.Select(item => item.Name));
        Assert.All(items, item => Assert.Equal(((Guid?)creatorMemberId, (Guid?)creatorMemberId), (item.CreatedByMemberId, item.ChangedByMemberId)));
    }

    [Fact]
    public async Task RunAsync_ListHasSameName_AddsOwnItem()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var existingItemId = Guid.NewGuid();
        await device.SyncShoppingAsync(device.CreateItem(listId, existingItemId, api.TimeProvider.GetUtcNow(), SyncTestDevice.ItemFields("Brot", "bakery")));
        var existingItem = await ReadItemAsync(api, existingItemId);
        api.AiProvider.AnswerWithText(ThreeArticles);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(["Bananen", "Brot", "Brot", "Tomaten"], (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Equal(existingItem.Version, (await ReadItemAsync(api, existingItemId)).Version);
    }

    [Fact]
    public async Task RunAsync_SeveralRawItems_StartsWithEarliestArrival()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api, "earlier arrival");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "later arrival", deviceClockAhead: TimeSpan.FromMinutes(-10));
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Collection(
            api.AiProvider.Requests,
            request => Assert.Contains("earlier arrival", request.Body, StringComparison.Ordinal),
            request => Assert.Contains("later arrival", request.Body, StringComparison.Ordinal)
        );
    }

    [Fact]
    public async Task RunAsync_CheckedItem_IsRefinedOncePutBack()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, checkedItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.SetFieldAsync(api, device, listId, checkedItemId, "checked", true);
        var openItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "open");
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api);
        var checkedItem = await ReadItemAsync(api, checkedItemId);
        var openItem = await ReadItemAsync(api, openItemId);
        await ItemRefinementSteps.SetFieldAsync(api, device, listId, checkedItemId, "checked", false);
        await ItemRefinementSteps.RunAsync(api);
        var putBackItem = await ReadItemAsync(api, checkedItemId);

        Assert.Equal((RawText, true), (checkedItem.Name, checkedItem.AiPending));
        Assert.Equal(("Hafermilch", false), (openItem.Name, openItem.AiPending));
        Assert.Equal(("Hafermilch", false), (putBackItem.Name, putBackItem.AiPending));
        Assert.Equal(2, api.AiProvider.Requests.Count);
    }

    [Fact]
    public async Task RunAsync_ChangedItem_IsNotCalled()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, changedItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.SetFieldAsync(api, device, listId, changedItemId, "category", "fruits");
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "open");
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Contains("open", Assert.Single(api.AiProvider.Requests).Body, StringComparison.Ordinal);
        Assert.Equal(RawText, (await ReadItemAsync(api, changedItemId)).Name);
    }

    [Theory]
    [InlineData("checked")]
    [InlineData("changed")]
    [InlineData("deleted")]
    public async Task RunAsync_ItemChangedDuringCall_DiscardsResult(string change)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.Answer = async (_, _) =>
        {
            await ChangeItemAsync(api, device, listId, itemId, change);
            return AiProviderHttpMessageHandler.CreateText(ThreeArticles);
        };

        await ItemRefinementSteps.RunAsync(api);

        (string, bool)[] expectedItems = change switch
        {
            "checked" => [(RawText, true)],
            "changed" => [("Milch", false)],
            _ => [],
        };
        Assert.Equal(expectedItems, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => (item.Name, item.AiPending)));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Single(api.AiProvider.Requests);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task RunAsync_ListDeletedDuringCall_LeavesNothing(bool isLastAttempt)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        if (isLastAttempt)
        {
            await FailUntilLastAttemptAsync(api);
        }

        api.AiProvider.Answer = async (_, _) =>
        {
            await device.SyncShoppingAsync(device.DeleteList(listId, api.TimeProvider.GetUtcNow()));
            return isLastAttempt ? AiProviderHttpMessageHandler.CreateOutage() : AiProviderHttpMessageHandler.CreateText(ThreeArticles);
        };

        await ItemRefinementSteps.RunAsync(api);

        Assert.Null(await ShoppingListQueries.ReadListAsync(api, listId));
        Assert.Empty(await ShoppingListQueries.ReadItemsAsync(api, listId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Theory]
    [InlineData("noArticle")]
    [InlineData("nameEmpty")]
    [InlineData("nameTooLong")]
    [InlineData("nameWithNullCharacter")]
    [InlineData("unitUnknown")]
    [InlineData("categoryUnknown")]
    [InlineData("laterArticleOutOfRange")]
    [InlineData("articleNull")]
    [InlineData("noJson")]
    [InlineData("refusal")]
    [InlineData("cutOff")]
    [InlineData("inputTooLarge")]
    public async Task RunAsync_UnusableAnswer_KeepsTextAndClearsMarker(string scenario)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var rawItem = await ReadItemAsync(api, itemId);
        api.AiProvider.Answer = (_, _) => Task.FromResult(CreateAnswer());
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        await ItemRefinementSteps.RunAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        await ItemRefinementSteps.RunAsync(api);

        var item = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId));
        AssertKeptWithoutMarker(rawItem, item);
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));

        HttpResponseMessage CreateAnswer() =>
            scenario switch
            {
                "noArticle" => CreateArticlesAnswer(),
                "nameEmpty" => CreateArticlesAnswer((" ", null, null, "bakery")),
                "nameTooLong" => CreateArticlesAnswer((new string('a', 257), null, null, "bakery")),
                "nameWithNullCharacter" => CreateArticlesAnswer(("Br\0ot", null, null, "bakery")),
                "unitUnknown" => CreateArticlesAnswer(("Brot", 1, "loaf", "bakery")),
                "categoryUnknown" => CreateArticlesAnswer(("Brot", null, null, "bread")),
                "laterArticleOutOfRange" => CreateArticlesAnswer(("Brot", null, null, "bakery"), ("Milch", 0, "liter", "dairy")),
                "articleNull" => AiProviderHttpMessageHandler.CreateText("""{"articles":[null]}"""),
                "noJson" => AiProviderHttpMessageHandler.CreateText("Bananen, Brot"),
                "refusal" => AiProviderHttpMessageHandler.CreateText(ThreeArticles, "refusal"),
                "cutOff" => AiProviderHttpMessageHandler.CreateText(ThreeArticles, "max_tokens"),
                "inputTooLarge" => AiProviderHttpMessageHandler.CreateError(413, "request_too_large"),
                _ => throw new ArgumentOutOfRangeException(nameof(scenario), scenario, null),
            };

        static HttpResponseMessage CreateArticlesAnswer(params (string, decimal?, string?, string)[] articles) =>
            AiProviderHttpMessageHandler.CreateText(ItemRefinementSteps.CreateArticles(articles));
    }

    [Fact]
    public async Task RunAsync_ListFull_KeepsText()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:DataTypes:shoppingListItem:MaxRecordsPerScope"] = "2" }
        );
        var (_, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var rawItem = await ReadItemAsync(api, itemId);
        api.AiProvider.AnswerWithText(ThreeArticles);

        await ItemRefinementSteps.RunAsync(api);

        AssertKeptWithoutMarker(rawItem, Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)));
    }

    [Fact]
    public async Task RunAsync_ArticlesFillListExactly_WritesAll()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:DataTypes:shoppingListItem:MaxRecordsPerScope"] = "3" }
        );
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
    }

    [Fact]
    public async Task RunAsync_Outage_RetriesAcrossRestartThenGivesUp()
    {
        var timeProvider = new FakeTimeProvider(new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero));
        var aiProvider = new AiProviderHttpMessageHandler();
        ShoppingListItem rawItem;
        await using (var firstApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider, aiProvider: aiProvider))
        {
            var (_, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(firstApi);
            rawItem = await ReadItemAsync(firstApi, itemId);
            await ItemRefinementSteps.RunAsync(firstApi);
            await AssertCalledAgainAfterAsync(firstApi, RetryDelays[0]);
        }

        await using (var secondApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider, aiProvider: aiProvider))
        {
            await AssertCalledAgainAfterAsync(secondApi, RetryDelays[1]);
            var waitingItem = await ReadItemAsync(secondApi, rawItem.Id);
            Assert.Equal((RawText, true), (waitingItem.Name, waitingItem.AiPending));
            await AssertCalledAgainAfterAsync(secondApi, RetryDelays[2]);
            AssertKeptWithoutMarker(rawItem, await ReadItemAsync(secondApi, rawItem.Id));
            Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(secondApi));
        }

        await using var thirdApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider, aiProvider: aiProvider);
        timeProvider.Advance(TimeSpan.FromDays(1));
        await ItemRefinementSteps.RunAsync(thirdApi);
        Assert.Equal(1 + RetryDelays.Length, aiProvider.Requests.Count);
    }

    [Theory]
    [InlineData("overloaded")]
    [InlineData("rateLimited")]
    [InlineData("accessDenied")]
    [InlineData("unknownBadRequest")]
    [InlineData("connectionLost")]
    [InlineData("unreadableBody")]
    [InlineData("unexpectedException")]
    public async Task RunAsync_OutageEnds_RefinesWithoutDuplicates(string failure)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.Answer = (_, _) =>
            Task.FromResult(
                failure switch
                {
                    "overloaded" => AiProviderHttpMessageHandler.CreateOutage(),
                    "rateLimited" => AiProviderHttpMessageHandler.CreateError(429, "rate_limit_error"),
                    "accessDenied" => AiProviderHttpMessageHandler.CreateError(403, "permission_error"),
                    "unknownBadRequest" => AiProviderHttpMessageHandler.CreateError(400, "invalid_request_error"),
                    "connectionLost" => throw new HttpRequestException("The connection failed on purpose."),
                    "unreadableBody" => new HttpResponseMessage { Content = new StringContent("no JSON") },
                    _ => throw new InvalidOperationException("The call failed on purpose."),
                }
            );
        await ItemRefinementSteps.RunAsync(api);
        var waitingItem = await ReadItemAsync(api, itemId);

        api.AiProvider.AnswerWithText(ThreeArticles);
        await AssertCalledAgainAfterAsync(api, RetryDelays[0]);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal((RawText, true), (waitingItem.Name, waitingItem.AiPending));
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Equal([ApiKeys[0], ApiKeys[0]], api.AiProvider.Requests.Select(request => request.ApiKey));
    }

    [Fact]
    public async Task RunAsync_CheckedWhileRetrying_StartsAtZeroOncePutBack()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await FailUntilLastAttemptAsync(api);

        await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);
        await ItemRefinementSteps.RunAsync(api);
        var callsWhileChecked = api.AiProvider.Requests.Count;
        var checkedItem = await ReadItemAsync(api, itemId);
        await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", false);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(RetryDelays.Length, callsWhileChecked);
        Assert.Equal((RawText, true), (checkedItem.Name, checkedItem.AiPending));
        foreach (var delay in RetryDelays)
        {
            Assert.True((await ReadItemAsync(api, itemId)).AiPending);
            await AssertCalledAgainAfterAsync(api, delay);
        }

        Assert.False((await ReadItemAsync(api, itemId)).AiPending);
    }

    [Theory]
    [InlineData("changed")]
    [InlineData("deleted")]
    public async Task RunAsync_DeletedOrChangedWhileRetrying_IsNotCalled(string change)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        await ChangeItemAsync(api, device, listId, itemId, change);
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "open");
        api.TimeProvider.Advance(RetryDelays[0]);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(2, api.AiProvider.Requests.Count);
        Assert.Contains("open", api.AiProvider.Requests.Last().Body, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Sync_ItemDeletedWhileRetrying_RemovesRefinement()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var otherItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "open");
        await ItemRefinementSteps.RunAsync(api);

        await ItemRefinementSteps.DeleteItemAsync(api, device, listId, itemId);

        Assert.Equal(otherItemId, Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api)).ItemId);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task RunAsync_CheckedDuringLastCall_IsRefinedOncePutBack(bool isPutBackDuringCall)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await FailUntilLastAttemptAsync(api);
        api.AiProvider.Answer = async (_, _) =>
        {
            await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);
            if (isPutBackDuringCall)
            {
                await PutBackAsync();
            }

            return AiProviderHttpMessageHandler.CreateOutage();
        };

        await ItemRefinementSteps.RunAsync(api);
        var itemAfterLastCall = await ReadItemAsync(api, itemId);
        api.AiProvider.AnswerWithText(ThreeArticles);
        if (!isPutBackDuringCall)
        {
            await PutBackAsync();
        }

        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal((RawText, true, !isPutBackDuringCall), (itemAfterLastCall.Name, itemAfterLastCall.AiPending, itemAfterLastCall.Checked));
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));

        Task PutBackAsync()
        {
            api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
            return ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", false);
        }
    }

    [Fact]
    public async Task RunAsync_UnusableAnswerWhileChecked_ClearsMarker()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.Answer = async (_, _) =>
        {
            await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);
            return AiProviderHttpMessageHandler.CreateText("no result");
        };

        await ItemRefinementSteps.RunAsync(api);
        var checkedItem = await ReadItemAsync(api, itemId);
        await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", false);
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal((RawText, true, false), (checkedItem.Name, checkedItem.Checked, checkedItem.AiPending));
        Assert.Single(api.AiProvider.Requests);
    }

    [Fact]
    public async Task RunAsync_NoAnswerWithinSixtySeconds_IsCounted()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();

        api.TimeProvider.Advance(TimeSpan.FromSeconds(60));
        await WaitForAsync(run);

        Assert.Equal(1, Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api)).FailedAttempts);
    }

    [Fact]
    public async Task RunAsync_SecondKeyAfterSlowRefusal_SharesTheSixtySeconds()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await ItemRefinementSteps.CreateRawItemAsync(api);
        var firstAnswer = new HeldAiAnswer();
        var secondAnswer = new HeldAiAnswer();
        api.AiProvider.Answer = (request, cancellationToken) =>
            (request.ApiKey == ApiKeys[0] ? firstAnswer : secondAnswer).AnswerAsync(cancellationToken);
        var run = ItemRefinementSteps.RunAsync(api);
        await firstAnswer.WaitForCallAsync();

        api.TimeProvider.Advance(TimeSpan.FromSeconds(40));
        firstAnswer.Release(AiProviderHttpMessageHandler.CreateError(401, "authentication_error"));
        await secondAnswer.WaitForCallAsync();
        api.TimeProvider.Advance(TimeSpan.FromSeconds(20));
        await WaitForAsync(run);

        Assert.Equal(1, Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api)).FailedAttempts);
    }

    [Theory]
    [InlineData("refused")]
    [InlineData("paymentRequired")]
    [InlineData("spendLimitReached")]
    [InlineData("creditBalanceTooLow")]
    [InlineData("usageLimitReached")]
    [InlineData("workspaceUsageLimitReached")]
    public async Task RunAsync_KeyUnusable_UsesNextKeyAndSkipsItForOneMinute(string reason)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.Answer = (request, _) =>
            Task.FromResult(request.ApiKey == ApiKeys[0] ? CreateRejection() : AiProviderHttpMessageHandler.CreateText(OneArticle));

        await ItemRefinementSteps.RunAsync(api);
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        await ItemRefinementSteps.RunAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(
            [ApiKeys[0], ApiKeys[1], ApiKeys[1], ApiKeys[0], ApiKeys[1]],
            api.AiProvider.Requests.Select(request => request.ApiKey)
        );
        Assert.All(await ShoppingListQueries.ReadItemsAsync(api, listId), item => Assert.Equal("Hafermilch", item.Name));

        HttpResponseMessage CreateRejection() =>
            reason switch
            {
                "refused" => AiProviderHttpMessageHandler.CreateError(401, "authentication_error"),
                "paymentRequired" => AiProviderHttpMessageHandler.CreateError(402, "billing_error"),
                "spendLimitReached" => AiProviderHttpMessageHandler.CreateError(429, "rate_limit_error", errorCode: "enforced_spend_limit_reached"),
                "creditBalanceTooLow" => AiProviderHttpMessageHandler.CreateError(400, "invalid_request_error", "Your credit balance is too low."),
                "usageLimitReached" => AiProviderHttpMessageHandler.CreateError(
                    400,
                    "invalid_request_error",
                    "You have reached your specified API usage limits."
                ),
                "workspaceUsageLimitReached" => AiProviderHttpMessageHandler.CreateError(
                    400,
                    "invalid_request_error",
                    "You have reached your specified workspace API usage limits."
                ),
                _ => throw new ArgumentOutOfRangeException(nameof(reason), reason, null),
            };
    }

    [Fact]
    public async Task RunAsync_AllKeysUnusable_IsRetriedLater()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.Answer = (_, _) => Task.FromResult(AiProviderHttpMessageHandler.CreateError(402, "billing_error"));
        await ItemRefinementSteps.RunAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        api.TimeProvider.Advance(RetryDelays[0]);
        await ItemRefinementSteps.RunAsync(api);
        var callsWhileKeysSkipped = api.AiProvider.Requests.Count;

        api.TimeProvider.Advance(RetryDelays[1]);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(ApiKeys.Length, callsWhileKeysSkipped);
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task RunAsync_InterruptedBetweenArticles_FinishesWithoutDuplicates(bool checksFirstArticle)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await administration.FailWritesOfItemAsync("Tomaten", DiskFull);
        await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api));
        var itemsAfterInterruption = await ShoppingListQueries.ReadItemsAsync(api, listId);
        await administration.StopFailingWritesOfItemAsync();
        if (checksFirstArticle)
        {
            await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);
        }

        await using var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, aiProvider: api.AiProvider);
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(otherApi);

        Assert.Equal(["Bananen", "Brot"], itemsAfterInterruption.Select(item => item.Name));
        var items = await ShoppingListQueries.ReadItemsAsync(api, listId);
        Assert.Equal(ThreeNames, items.Select(item => item.Name));
        Assert.Equal([checksFirstArticle, false, false], items.Select(item => item.Checked));
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Theory]
    [InlineData("Bananen", new string[] { RawText })]
    [InlineData("Brot", new string[] { "Bananen", "Tomaten" })]
    public async Task RunAsync_ArticleFails_IsWrittenByRetryWithoutSecondCall(string failingArticle, string[] namesAfterFailure)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await administration.FailWritesOfItemAsync(failingArticle, QueryCanceled);
        await ItemRefinementSteps.RunAsync(api);
        var itemsAfterFailure = await ShoppingListQueries.ReadItemsAsync(api, listId);
        await administration.StopFailingWritesOfItemAsync();

        api.TimeProvider.Advance(RetryDelays[0]);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(namesAfterFailure, itemsAfterFailure.Select(item => item.Name));
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Theory]
    [InlineData("Bananen", new string[] { RawText })]
    [InlineData("Brot", new string[] { "Bananen", "Tomaten" })]
    public async Task RunAsync_ArticleAlwaysFails_GivesUpAfterOneCall(string failingArticle, string[] expectedNames)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await new DatabaseAdministration(connectionString).FailWritesOfItemAsync(failingArticle, QueryCanceled);
        await ItemRefinementSteps.RunAsync(api);

        foreach (var delay in RetryDelays)
        {
            Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api));
            api.TimeProvider.Advance(delay);
            await ItemRefinementSteps.RunAsync(api);
        }

        Assert.Equal(expectedNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.False((await ReadItemAsync(api, itemId)).AiPending);
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_LaterArticleAlwaysFailsWhileFirstIsChecked_GivesUp()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await new DatabaseAdministration(connectionString).FailWritesOfItemAsync("Brot", QueryCanceled);
        await ItemRefinementSteps.RunAsync(api);
        await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);

        api.TimeProvider.Advance(RetryDelays[0]);
        // Checking restarts the count of failed attempts
        await FailUntilLastAttemptAsync(api);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(["Bananen", "Tomaten"], (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_TwoInstances_CallOncePerItem()
    {
        const int itemCount = 30;
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, aiProvider: api.AiProvider);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        for (var index = 1; index < itemCount; index++)
        {
            await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        }

        api.AiProvider.AnswerWithText(ThreeArticles);

        await Task.WhenAll(Enumerable.Range(0, 8).Select(index => ItemRefinementSteps.RunAsync(index % 2 == 0 ? api : otherApi)));

        Assert.Equal(itemCount, api.AiProvider.Requests.Count);
        Assert.Equal(
            ThreeNames.Select(name => (name, itemCount)),
            (await ShoppingListQueries.ReadItemsAsync(api, listId)).CountBy(item => item.Name).Select(count => (count.Key, count.Value))
        );
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_ClaimLostDuringCall_LateAnswerChangesNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        // Its clock stands still, so the call does not reach its time limit when the claim ends
        await using var stuckApi = await ApiHost.StartAsync(connectionString);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var lateAnswer = stuckApi.AiProvider.HoldAnswer();
        var lateRun = ItemRefinementSteps.RunAsync(stuckApi);
        await lateAnswer.WaitForCallAsync();
        await ItemRefinementSteps.RunAsync(api);
        var callsWhileClaimed = api.AiProvider.Requests.Count;
        api.TimeProvider.Advance(ClaimDuration);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();

        lateAnswer.Release(AiProviderHttpMessageHandler.CreateText(ThreeArticles));
        await WaitForAsync(lateRun);
        var itemAfterLateAnswer = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId));
        answer.Release(AiProviderHttpMessageHandler.CreateText(OneArticle));
        await WaitForAsync(run);

        Assert.Equal(0, callsWhileClaimed);
        Assert.Equal((RawText, true), (itemAfterLateAnswer.Name, itemAfterLateAnswer.AiPending));
        Assert.Equal("Hafermilch", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)).Name);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_Cancelled_IsNotCounted()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        using var cancellation = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        var run = ItemRefinementSteps.RunAsync(api, cancellation.Token);
        await answer.WaitForCallAsync();

        await cancellation.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => run);
        var refinement = Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api));
        api.AiProvider.AnswerWithText(ThreeArticles);
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(0, refinement.FailedAttempts);
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task RunAsync_CreatorDeletesAccount_KeepsTextWithoutCall(bool isOnlyMarkedForDeletion)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (owner, listId, ownerItemId) = await ItemRefinementSteps.CreateRawItemAsync(api, "open");
        var creator = await SyncTestDevice.SignInAsync(api);
        await SharingSteps.AddMemberAsync(api, owner, creator, listId);
        var retriedItemId = await ItemRefinementSteps.AddRawItemAsync(api, creator, listId);
        await ItemRefinementSteps.RunAsync(api);
        var newItemId = await ItemRefinementSteps.AddRawItemAsync(api, creator, listId);
        var callsBeforeDeletion = api.AiProvider.Requests.Count;
        api.AuthService.ResponseStatusCode = isOnlyMarkedForDeletion ? HttpStatusCode.ServiceUnavailable : HttpStatusCode.NoContent;
        Assert.Equal(isOnlyMarkedForDeletion ? HttpStatusCode.BadGateway : HttpStatusCode.NoContent, await api.DeleteMeAsync(creator.AuthUserId));
        api.AiProvider.AnswerWithText(OneArticle);
        api.TimeProvider.Advance(RetryDelays[0]);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Contains("open", Assert.Single(api.AiProvider.Requests.Skip(callsBeforeDeletion)).Body, StringComparison.Ordinal);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, ownerItemId)).Name);
        foreach (var itemId in (Guid[])[retriedItemId, newItemId])
        {
            var item = await ReadItemAsync(api, itemId);
            Assert.Equal((RawText, false), (item.Name, item.AiPending));
        }

        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_CreatorDeletesAccountDuringCall_DiscardsResult()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (owner, listId, ownerItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.DeleteItemAsync(api, owner, listId, ownerItemId);
        var creator = await SyncTestDevice.SignInAsync(api);
        await SharingSteps.AddMemberAsync(api, owner, creator, listId);
        await ItemRefinementSteps.AddRawItemAsync(api, creator, listId);
        api.AiProvider.Answer = async (_, _) =>
        {
            Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(creator.AuthUserId));
            return AiProviderHttpMessageHandler.CreateText(ThreeArticles);
        };

        await ItemRefinementSteps.RunAsync(api);

        var item = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId));
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Single(api.AiProvider.Requests);
    }

    [Fact]
    public async Task RunAsync_ClaimMeetsAccountDeletion_NextRunClearsMarker()
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (owner, listId, ownerItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.DeleteItemAsync(api, owner, listId, ownerItemId);
        var creator = await SyncTestDevice.SignInAsync(api);
        await SharingSteps.AddMemberAsync(api, owner, creator, listId);
        var itemId = await ItemRefinementSteps.AddRawItemAsync(api, creator, listId);
        await creator.LeaveValidAsync(listId);
        Task run;
        await using (var deletion = await administration.BeginUserDeletionAsync(creator.AccountId))
        {
            run = ItemRefinementSteps.RunAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            await deletion.CommitAsync();
        }

        var exception = await Assert.ThrowsAsync<PostgresException>(() => run);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(PostgresErrorCodes.ForeignKeyViolation, exception.SqlState);
        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Empty(api.AiProvider.Requests);
    }

    [Fact]
    public async Task RunAsync_DeviceClockAhead_WaitsForServerClock()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var itemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "ahead", deviceClockAhead: TimeSpan.FromMinutes(3));
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api);
        var callsBeforeDeviceTime = api.AiProvider.Requests.Count;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(3));
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(1, callsBeforeDeviceTime);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
        Assert.Equal(2, api.AiProvider.Requests.Count);
    }

    [Fact]
    public async Task ExecuteAsync_SwitchedOnLater_RefinesOldItem()
    {
        FakeTimeProvider timeProvider;
        Guid listId;
        await using (var switchedOffApi = await ApiHost.StartAsync(connectionString))
        {
            timeProvider = switchedOffApi.TimeProvider;
            (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(switchedOffApi);
        }

        timeProvider.Advance(TimeSpan.FromDays(400));
        await using var api = await StartWithServiceAsync(timeProvider, ThreeArticles);

        await AdvanceUntilAsync(api, async () => (await ShoppingListQueries.ReadItemsAsync(api, listId)).Count == ThreeNames.Length);
    }

    [Fact]
    public async Task ExecuteAsync_StoppedDuringCall_NextInstanceRefines()
    {
        FakeTimeProvider timeProvider;
        Guid listId;
        await using (var stoppedApi = await StartWithServiceAsync(timeProvider: null, ThreeArticles))
        {
            timeProvider = stoppedApi.TimeProvider;
            var answer = stoppedApi.AiProvider.HoldAnswer();
            (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(stoppedApi);
            await AdvanceUntilClaimedAsync(stoppedApi);
            await answer.WaitForCallAsync();
        }

        await using var api = await StartWithServiceAsync(timeProvider, ThreeArticles);

        var refinement = Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal(0, refinement.FailedAttempts);
        await AdvanceUntilAsync(api, async () => (await ShoppingListQueries.ReadItemsAsync(api, listId)).Count == ThreeNames.Length);
    }

    [Fact]
    public async Task ExecuteAsync_DatabaseDisturbed_LogsAndRefinesLater()
    {
        var administration = new DatabaseAdministration(connectionString);
        var logRecords = new List<LogRecord>();
        await using var api = await StartWithServiceAsync(timeProvider: null, ThreeArticles, logRecords);
        await administration.FailWritesOfItemAsync("Bananen", DiskFull);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await AdvanceUntilClaimedAsync(api);
        await WaitUntilAsync(() => Task.FromResult(logRecords.ToArray().Any(logRecord => logRecord.EventId.Name == "ItemRefinementInterrupted")));

        await administration.StopFailingWritesOfItemAsync();

        await AdvanceUntilAsync(api, async () => (await ShoppingListQueries.ReadItemsAsync(api, listId)).Count == ThreeNames.Length);
        Assert.Single(api.AiProvider.Requests);
    }

    private static List<SyncedItem> GetSyncedItems(SyncResponse response, Guid listId) =>
        [
            .. Assert
                .Single(response.Scopes, block => block.ScopeId == listId)
                .Records.Where(record => record.DataType == SyncTestDevice.ShoppingListItemDataType)
                .Select(record => record.Fields.Deserialize<SyncedItem>(JsonSerializerOptions.Web)!)
                .OrderBy(item => item.Name, StringComparer.Ordinal),
        ];

    private static async Task<ShoppingListItem> ReadItemAsync(ApiHost api, Guid itemId) =>
        Assert.IsType<ShoppingListItem>(await ShoppingListQueries.ReadItemAsync(api, itemId));

    private static void AssertKeptWithoutMarker(ShoppingListItem rawItem, ShoppingListItem item) =>
        Assert.Equal(
            (rawItem.Id, rawItem.Name, rawItem.Category, rawItem.ChangedAt, rawItem.ChangedByMemberId, false),
            (item.Id, item.Name, item.Category, item.ChangedAt, item.ChangedByMemberId, item.AiPending)
        );

    private static Task ChangeItemAsync(ApiHost api, SyncTestDevice device, Guid listId, Guid itemId, string change) =>
        change switch
        {
            "checked" => ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true),
            "changed" => ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "name", "Milch"),
            "deleted" => ItemRefinementSteps.DeleteItemAsync(api, device, listId, itemId),
            _ => throw new ArgumentOutOfRangeException(nameof(change), change, null),
        };

    private static async Task FailUntilLastAttemptAsync(ApiHost api)
    {
        api.AiProvider.AnswerWithOutage();
        foreach (var delay in RetryDelays)
        {
            await ItemRefinementSteps.RunAsync(api);
            api.TimeProvider.Advance(delay);
        }
    }

    private static async Task AssertCalledAgainAfterAsync(ApiHost api, TimeSpan delay)
    {
        var callCount = api.AiProvider.Requests.Count;
        api.TimeProvider.Advance(delay - TimeSpan.FromMilliseconds(1));
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal(callCount, api.AiProvider.Requests.Count);
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal(callCount + 1, api.AiProvider.Requests.Count);
    }

    private static Task WaitForAsync(Task run) => run.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);

    private Task<ApiHost> StartWithServiceAsync(FakeTimeProvider? timeProvider, string answer, ICollection<LogRecord>? logRecords = null)
    {
        var aiProvider = new AiProviderHttpMessageHandler();
        aiProvider.AnswerWithText(answer);
        return ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["ItemRefinement:Enabled"] = "true" },
            logRecords: logRecords,
            timeProvider: timeProvider,
            aiProvider: aiProvider
        );
    }

    // The clock stands still from the claim on, otherwise a slow call reaches its time limit or loses its claim
    private static Task AdvanceUntilClaimedAsync(ApiHost api) =>
        AdvanceUntilAsync(api, async () => await ItemRefinementSteps.ReadRefinementsAsync(api) is not []);

    // The service registers its next timer only after the previous run, so the clock moves on until the condition holds
    private static Task AdvanceUntilAsync(ApiHost api, Func<Task<bool>> condition) =>
        WaitUntilAsync(async () =>
        {
            if (await condition())
            {
                return true;
            }

            api.TimeProvider.Advance(TimeSpan.FromSeconds(5));
            return false;
        });

    private static async Task WaitUntilAsync(Func<Task<bool>> condition)
    {
        var start = Stopwatch.GetTimestamp();
        while (!await condition())
        {
            Assert.True(Stopwatch.GetElapsedTime(start) < TimeSpan.FromSeconds(20), "The refinement service did not get there within 20 seconds.");
            await Task.Delay(TimeSpan.FromMilliseconds(20), TestContext.Current.CancellationToken);
        }
    }

    private sealed record SyncedItem(string Name, decimal? Quantity, string? Unit, string Category, string Language, bool AiPending);
}
