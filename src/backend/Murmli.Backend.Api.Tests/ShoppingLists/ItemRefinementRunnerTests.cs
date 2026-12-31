using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Extensions;
using Murmli.Backend.Data.ShoppingLists;
using Murmli.Backend.Sync.Protocol;
using Npgsql;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.ShoppingLists;

public class ItemRefinementRunnerTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string RawText = ItemRefinementSteps.RawText;

    private const int Price = 7;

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

    private static readonly TimeSpan SettingsCacheDuration = TimeSpan.FromMinutes(1);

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
    public async Task RunAsync_Answered_KeepsUsageOfAnsweringModelForOrder()
    {
        const string answeringModel = "other-test-model";
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, _, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.Answer = (_, _) =>
        {
            api.TimeProvider.Advance(TimeSpan.FromSeconds(5));
            return Task.FromResult(AiProviderHttpMessageHandler.CreateText(OneArticle, model: answeringModel));
        };

        await ItemRefinementSteps.RunAsync(api);

        var bookings = (await CreditQueries.ReadAsync(api, device.AccountId)).Bookings;
        var debit = Assert.Single(bookings, booking => booking.Kind == CreditBookingKind.Debit);
        var usage = Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
        Assert.Equal(
            (debit.Id, CreditActionKind.RefineShoppingListItem, answeringModel, 3, 2, api.TimeProvider.GetUtcNow()),
            (usage.OrderId, usage.ActionKind, usage.Model, usage.InputTokens, usage.OutputTokens, usage.AnsweredAt)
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
        var (creator, creatorMemberId, listId, _) = await CreateRawItemOfMemberAsync(api);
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

    [Fact]
    public async Task RunAsync_PriceAboveBalance_DebitsFullPriceAndLeavesNextItemRaw()
    {
        await using var api = await StartWithCreditsAsync(1);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        var nextItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "next");
        var balanceDuringCall = 0;
        api.AiProvider.Answer = async (_, _) =>
        {
            balanceDuringCall = await CreditSteps.GetBalanceAsync(api, device.AccountId);
            return AiProviderHttpMessageHandler.CreateText(OneArticle);
        };

        await ItemRefinementSteps.RunAsync(api);

        var item = await ReadItemAsync(api, itemId);
        var nextItem = await ReadItemAsync(api, nextItemId);
        Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending));
        Assert.Equal(("next", true), (nextItem.Name, nextItem.AiPending));
        Assert.Equal((1 - Price, 1 - Price), (balanceDuringCall, await CreditSteps.GetBalanceAsync(api, device.AccountId)));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Single(api.AiProvider.Requests);
    }

    [Fact]
    public async Task RunAsync_GrantAfterMissingCover_RefinesOldestItemsUntilBalanceIsUsedUp()
    {
        await using var api = await StartWithCreditsAsync(0);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api, "item 0");
        var otherListId = Guid.NewGuid();
        await device.SyncShoppingAsync(device.CreateList(otherListId, api.TimeProvider.GetUtcNow(), "other list"));
        for (var index = 1; index < 4; index++)
        {
            api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
            await ItemRefinementSteps.AddRawItemAsync(api, device, index % 2 == 0 ? listId : otherListId, $"item {index}");
        }

        api.AiProvider.AnswerWithText(OneArticle);
        await ItemRefinementSteps.RunAsync(api);
        var callsWithoutCover = api.AiProvider.Requests.Count;
        var bookingsWithoutCover = await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId);
        var refinementsWithoutCover = await ItemRefinementSteps.ReadRefinementsAsync(api);
        await using (var grantingApi = await StartWithCreditsAsync(0, api))
        {
            await CreditSteps.GrantAsync(grantingApi, device.AccountId, "grant-1", Price + 1);
        }

        await ItemRefinementSteps.RunAsync(api);
        var callsAfterFirstGrant = api.AiProvider.Requests.Count;
        await CreditSteps.GrantAsync(api, device.AccountId, "grant-2", Price);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal((0, 2), (callsWithoutCover, callsAfterFirstGrant));
        Assert.Equal((0, 0), bookingsWithoutCover);
        Assert.Empty(refinementsWithoutCover);
        Assert.Collection(
            api.AiProvider.Requests,
            request => Assert.Contains("item 0", request.Body, StringComparison.Ordinal),
            request => Assert.Contains("item 1", request.Body, StringComparison.Ordinal),
            request => Assert.Contains("item 2", request.Body, StringComparison.Ordinal)
        );
        var waitingItem = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, otherListId), item => item.AiPending);
        Assert.Equal("item 3", waitingItem.Name);
    }

    [Fact]
    public async Task RunAsync_CorrectionBringsCover_RefinesWaitingItem()
    {
        await using var api = await StartWithCreditsAsync(0);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        await ItemRefinementSteps.RunAsync(api);
        var callsWithoutCover = api.AiProvider.Requests.Count;

        await CreditSteps.CorrectAsync(api, device.AccountId, "credit", Price + 1);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(0, callsWithoutCover);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
        Assert.Equal(1, await CreditSteps.GetBalanceAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_ReversalBringsCover_RefinesNextItemButNotTheFailedOne()
    {
        await using var api = await StartWithCreditsAsync(1);
        var (device, listId, failedItemId) = await ItemRefinementSteps.CreateRawItemAsync(api, "failing");
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        var nextItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId, "next");
        api.AiProvider.Answer = (request, _) =>
            Task.FromResult(
                AiProviderHttpMessageHandler.CreateText(request.Body.Contains("failing", StringComparison.Ordinal) ? "no result" : OneArticle)
            );

        await ItemRefinementSteps.RunAsync(api);

        var failedItem = await ReadItemAsync(api, failedItemId);
        Assert.Equal(("failing", false), (failedItem.Name, failedItem.AiPending));
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, nextItemId)).Name);
        Assert.Equal(2, api.AiProvider.Requests.Count);
        Assert.Equal((2, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Equal(1 - Price, await CreditSteps.GetBalanceAsync(api, device.AccountId));
    }

    // If the lookup found cover where the debit finds none, the run would never end
    [Fact(Timeout = 30_000)]
    public async Task RunAsync_OverdrawnLotOutweighsOthers_StartsNothing()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var api = await StartWithCreditsAsync(3);
        var (device, _, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", 10);
        await CreditSteps.GrantAsync(api, device.AccountId, "grant-1", 7);
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api, cancellationToken);
        var callsWithoutCover = api.AiProvider.Requests.Count;
        await CreditSteps.GrantAsync(api, device.AccountId, "grant-2", 1);
        await ItemRefinementSteps.RunAsync(api, cancellationToken);

        Assert.Equal(0, callsWithoutCover);
        Assert.Single(api.AiProvider.Requests);
    }

    [Theory]
    [InlineData("checked")]
    [InlineData("changed")]
    [InlineData("deleted")]
    [InlineData("listDeleted")]
    public async Task RunAsync_ItemChangedBeforeStart_BooksNothing(string change)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        Task run;
        await using (await administration.LockCreditBalanceAsync(device.AccountId))
        {
            run = ItemRefinementSteps.RunAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            await ChangeItemAsync(api, device, listId, itemId, change);
        }

        await run;

        Assert.Empty(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("checked")]
    [InlineData("changed")]
    [InlineData("deleted")]
    public async Task RunAsync_ItemChangedDuringCall_DiscardsResultAndKeepsDebit(string change)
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
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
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
        Assert.Equal((1, isLastAttempt ? 1 : 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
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
    public async Task RunAsync_UnusableAnswer_KeepsTextAndReversesOnce(string scenario)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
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
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Equal(scenario == "inputTooLarge" ? 0 : 1, (await ItemRefinementSteps.ReadUsagesAsync(api)).Count);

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
    public async Task RunAsync_ListFullBeforeRetryOfLaterArticle_SkipsItAndKeepsDebit()
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:DataTypes:shoppingListItem:MaxRecordsPerScope"] = "3" }
        );
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await administration.FailWritesOfItemAsync("Brot", QueryCanceled);
        await ItemRefinementSteps.RunAsync(api);
        await administration.StopFailingWritesAsync();
        await device.SyncShoppingAsync(device.CreateItem(listId, Guid.NewGuid(), api.TimeProvider.GetUtcNow(), SyncTestDevice.ItemFields("Milch")));

        api.TimeProvider.Advance(RetryDelays[0]);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(["Bananen", "Milch", "Tomaten"], (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_Outage_RetriesAcrossRestartThenGivesUp()
    {
        var timeProvider = new FakeTimeProvider(ApiHost.ClockStart);
        var aiProvider = new AiProviderHttpMessageHandler();
        ShoppingListItem rawItem;
        Guid accountId;
        await using (var firstApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider, aiProvider: aiProvider))
        {
            var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(firstApi);
            accountId = device.AccountId;
            rawItem = await ReadItemAsync(firstApi, itemId);
            await ItemRefinementSteps.RunAsync(firstApi);
            await AssertCalledAgainAfterAsync(firstApi, RetryDelays[0]);
        }

        await using (var secondApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider, aiProvider: aiProvider))
        {
            await AssertCalledAgainAfterAsync(secondApi, RetryDelays[1]);
            var waitingItem = await ReadItemAsync(secondApi, rawItem.Id);
            Assert.Equal((RawText, true), (waitingItem.Name, waitingItem.AiPending));
            Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(secondApi, accountId));
            await AssertCalledAgainAfterAsync(secondApi, RetryDelays[2]);
            AssertKeptWithoutMarker(rawItem, await ReadItemAsync(secondApi, rawItem.Id));
            Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(secondApi));
        }

        await using var thirdApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider, aiProvider: aiProvider);
        timeProvider.Advance(TimeSpan.FromDays(1));
        await ItemRefinementSteps.RunAsync(thirdApi);
        Assert.Equal(1 + RetryDelays.Length, aiProvider.Requests.Count);
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(thirdApi, accountId));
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
        Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
    }

    [Fact]
    public async Task RunAsync_OutageEndsWithoutCover_RefinesWithoutSecondDebit()
    {
        await using var api = await StartWithCreditsAsync(1);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        var balanceWhileRetrying = await CreditSteps.GetBalanceAsync(api, device.AccountId);

        api.AiProvider.AnswerWithText(OneArticle);
        await AssertCalledAgainAfterAsync(api, RetryDelays[0]);

        Assert.Equal(1 - Price, balanceWhileRetrying);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
        Assert.Equal(1 - Price, await CreditSteps.GetBalanceAsync(api, device.AccountId));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task RunAsync_CheckedWhileRetrying_StartsNewOrderOncePutBack(bool hasCover)
    {
        await using var api = await StartWithCreditsAsync(1);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await FailUntilLastAttemptAsync(api);

        await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);
        await ItemRefinementSteps.RunAsync(api);
        var callsWhileChecked = api.AiProvider.Requests.Count;
        var checkedItem = await ReadItemAsync(api, itemId);
        if (!hasCover)
        {
            await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
        }

        await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", false);
        await ItemRefinementSteps.RunAsync(api);
        if (!hasCover)
        {
            Assert.Equal(callsWhileChecked, api.AiProvider.Requests.Count);
            await CreditSteps.GrantAsync(api, device.AccountId, "grant", 1);
            await ItemRefinementSteps.RunAsync(api);
        }

        Assert.Equal(RetryDelays.Length, callsWhileChecked);
        Assert.Equal((RawText, true), (checkedItem.Name, checkedItem.AiPending));
        foreach (var delay in RetryDelays)
        {
            Assert.True((await ReadItemAsync(api, itemId)).AiPending);
            Assert.Equal((2, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
            await AssertCalledAgainAfterAsync(api, delay);
        }

        Assert.False((await ReadItemAsync(api, itemId)).AiPending);
        Assert.Equal((2, 2), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("checked")]
    [InlineData("changed")]
    [InlineData("deleted")]
    [InlineData("listDeleted")]
    public async Task RunAsync_ItemChangedWhileRetrying_ReversesOnce(string change)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        await ChangeItemAsync(api, device, listId, itemId, change);
        api.TimeProvider.Advance(RetryDelays[0] - TimeSpan.FromMilliseconds(1));
        await ItemRefinementSteps.RunAsync(api);
        var refinementsBeforeDue = await ItemRefinementSteps.ReadRefinementsAsync(api);
        var bookingsBeforeDue = await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId);

        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await ItemRefinementSteps.RunAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(itemId, Assert.Single(refinementsBeforeDue).ItemId);
        Assert.Equal((1, 0), bookingsBeforeDue);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Single(api.AiProvider.Requests);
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
            api.AiProvider.AnswerWithText(ThreeArticles);
            await ItemRefinementSteps.SetFieldAsync(api, device, listId, itemId, "checked", true);
            if (isPutBackDuringCall)
            {
                await PutBackAsync();
            }

            return AiProviderHttpMessageHandler.CreateOutage();
        };

        await ItemRefinementSteps.RunAsync(api);
        if (!isPutBackDuringCall)
        {
            var checkedItem = await ReadItemAsync(api, itemId);
            Assert.Equal((RawText, true, true), (checkedItem.Name, checkedItem.AiPending, checkedItem.Checked));
            await PutBackAsync();
            await ItemRefinementSteps.RunAsync(api);
        }

        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Equal((2, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));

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
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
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
    public async Task RunAsync_UnreadableKey_UsesTheNextOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        await new DatabaseAdministration(connectionString).MakeAiKeyUnreadableAsync(position: 1);
        api.TimeProvider.Advance(SettingsCacheDuration);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal([ApiKeys[1]], api.AiProvider.Requests.Select(request => request.ApiKey));
        Assert.Equal("Hafermilch", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)).Name);
    }

    [Fact]
    public async Task RunAsync_WithoutKey_CountsAFailedAttempt()
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Anthropic:ApiKeys"] = "none" });
        await ItemRefinementSteps.CreateRawItemAsync(api);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Empty(api.AiProvider.Requests);
        Assert.Equal(1, Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api)).FailedAttempts);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("other-provider")]
    public async Task RunAsync_ModelMissing_IsATechnicalFailure(string? providerOfTheModel)
    {
        var logRecords = new List<LogRecord>();
        await using (
            var api = await ApiHost.StartAsync(
                connectionString,
                new Dictionary<string, string?> { ["Anthropic:Model"] = "none" },
                logRecords: logRecords
            )
        )
        {
            if (providerOfTheModel is not null)
            {
                await new DatabaseAdministration(connectionString).AddAiActionModelAsync(
                    AiModelSteps.ActionKind,
                    providerOfTheModel,
                    ApiHost.AiProviderModel
                );
                api.TimeProvider.Advance(SettingsCacheDuration);
            }

            var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);

            await ItemRefinementSteps.RunAsync(api);

            Assert.Empty(api.AiProvider.Requests);
            Assert.Equal(1, Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api)).FailedAttempts);
            Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
            Assert.Equal(RawText, Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)).Name);
        }

        var error = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "AiModelMissing");
        Assert.Equal((5016, LogLevel.Error), (error.EventId.Id, error.LogLevel));
    }

    [Fact]
    public async Task RunAsync_KeysUnreadableFromDatabase_CountsNoFailedAttempt()
    {
        var dataProtection = new DisturbedDataProtectionProvider();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            configureServices: services => services.AddSingleton<IDataProtectionProvider>(dataProtection)
        );
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        api.TimeProvider.Advance(SettingsCacheDuration);
        dataProtection.IsDisturbed = true;

        await Assert.ThrowsAsync<NpgsqlException>(() => ItemRefinementSteps.RunAsync(api));

        Assert.Empty(api.AiProvider.Requests);
        Assert.Equal(0, Assert.Single(await ItemRefinementSteps.ReadRefinementsAsync(api)).FailedAttempts);
        dataProtection.IsDisturbed = false;
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal("Hafermilch", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)).Name);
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
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" }
        );
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await administration.FailWritesOfItemAsync("Tomaten", DiskFull);
        await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api));
        var itemsAfterInterruption = await ShoppingListQueries.ReadItemsAsync(api, listId);
        await administration.StopFailingWritesAsync();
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
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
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
        await administration.StopFailingWritesAsync();

        api.TimeProvider.Advance(RetryDelays[0]);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(namesAfterFailure, itemsAfterFailure.Select(item => item.Name));
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Theory]
    [InlineData("Bananen", "deleted")]
    [InlineData("Bananen", "listDeleted")]
    [InlineData("Brot", "deleted")]
    [InlineData("Brot", "listDeleted")]
    public async Task RunAsync_ItemDeletedBeforeRetryOfStoredResult_KeepsDebit(string failingArticle, string change)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await administration.FailWritesOfItemAsync(failingArticle, QueryCanceled);
        await ItemRefinementSteps.RunAsync(api);
        await administration.StopFailingWritesAsync();
        await ChangeItemAsync(api, device, listId, itemId, change);

        api.TimeProvider.Advance(RetryDelays[0]);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Single(api.AiProvider.Requests);
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("Bananen", new string[] { RawText })]
    [InlineData("Brot", new string[] { "Bananen", "Tomaten" })]
    public async Task RunAsync_ArticleAlwaysFails_GivesUpAfterOneCall(string failingArticle, string[] expectedNames)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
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
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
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

        foreach (var delay in RetryDelays)
        {
            api.TimeProvider.Advance(delay);
            await ItemRefinementSteps.RunAsync(api);
        }

        Assert.Equal(["Bananen", "Tomaten"], (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("ai.item_refinements")]
    [InlineData("billing.bookings")]
    public async Task RunAsync_InterruptedStart_LeavesNeitherOrderNorDebit(string failingTable)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        await administration.FailWritesAsync(failingTable, "INSERT", "true", QueryCanceled);

        await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api));
        var refinementsAfterInterruption = await ItemRefinementSteps.ReadRefinementsAsync(api);
        var bookingsAfterInterruption = await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId);
        await administration.StopFailingWritesAsync();
        await ItemRefinementSteps.RunAsync(api);

        Assert.Empty(refinementsAfterInterruption);
        Assert.Equal((0, 0), bookingsAfterInterruption);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
        Assert.Single(api.AiProvider.Requests);
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("ai.usages", "INSERT", "true")]
    [InlineData("ai.item_refinements", "UPDATE", "NEW.articles IS NOT NULL")]
    [InlineData("billing.bookings", "INSERT", "NEW.kind = 'reversal'")]
    [InlineData("shopping.items", "UPDATE", "NOT NEW.ai_pending")]
    [InlineData("ai.item_refinements", "DELETE", "true")]
    public async Task RunAsync_InterruptedWhileGivingUp_ReversesOnce(string failingTable, string operation, string condition)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await StartWithCreditsAsync(1, configuration: ("Database:MaxRetryDelay", "00:00:00.010"));
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText("no result");
        await administration.FailWritesAsync(failingTable, operation, condition, DiskFull);
        await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api));
        await administration.StopFailingWritesAsync();

        await using var otherApi = await StartWithCreditsAsync(1, api);
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(otherApi);
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        await ItemRefinementSteps.RunAsync(otherApi);

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("checked", "billing.bookings", "INSERT")]
    [InlineData("checked", "ai.item_refinements", "DELETE")]
    [InlineData("deleted", "billing.bookings", "INSERT")]
    public async Task RunAsync_InterruptedWhileReversingChangedItem_ReversesOnce(string change, string failingTable, string operation)
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        await ChangeItemAsync(api, device, listId, itemId, change);
        api.TimeProvider.Advance(RetryDelays[0]);
        await administration.FailWritesAsync(failingTable, operation, "true", QueryCanceled);
        await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api));
        await administration.StopFailingWritesAsync();

        await using var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, aiProvider: api.AiProvider);
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(otherApi);

        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData(1, true)]
    [InlineData(2, false)]
    public async Task RunAsync_CommitAnswerLost_BooksOnce(int lostCommit, bool isUsable)
    {
        var commits = new LostCommitAnswer();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            interceptor: commits
        );
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(isUsable ? OneArticle : "no result");
        commits.CommitsUntilLoss = lostCommit;

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(0, commits.CommitsUntilLoss);
        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((isUsable ? "Hafermilch" : RawText, false), (item.Name, item.AiPending));
        Assert.Single(api.AiProvider.Requests);
        Assert.Equal((1, isUsable ? 0 : 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AnswerToUsageInsertLost_WritesResultWithoutSecondCall()
    {
        var insert = new InterruptedInsert("ai.usages") { LosesNextAnswer = true };
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            interceptor: insert
        );
        var (_, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);

        await ItemRefinementSteps.RunAsync(api);

        Assert.False(insert.LosesNextAnswer);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
        Assert.Single(api.AiProvider.Requests);
        Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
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
    public async Task RunAsync_TwoInstancesWithoutCoverForAll_StartOnlyCoveredOrders()
    {
        const int itemCount = 20;
        const int coveredCount = 5;
        await using var api = await StartWithCreditsAsync((coveredCount - 1) * Price + 1);
        await using var otherApi = await StartWithCreditsAsync(0, api);
        var (device, listId, firstItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var itemIds = new List<Guid> { firstItemId };
        while (itemIds.Count < itemCount)
        {
            api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
            itemIds.Add(await ItemRefinementSteps.AddRawItemAsync(api, device, listId));
        }

        api.AiProvider.AnswerWithText(OneArticle);

        await Task.WhenAll(Enumerable.Range(0, 8).Select(index => ItemRefinementSteps.RunAsync(index % 2 == 0 ? api : otherApi)));

        Assert.Equal(coveredCount, api.AiProvider.Requests.Count);
        Assert.Equal((coveredCount, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Equal(1 - Price, await CreditSteps.GetBalanceAsync(api, device.AccountId));
        var waitingItems = (await ShoppingListQueries.ReadItemsAsync(api, listId)).Where(item => item.AiPending).Select(item => item.Id);
        Assert.Equal(itemIds.Skip(coveredCount).Order(), waitingItems.Order());
    }

    [Fact]
    public async Task RunAsync_BalanceOfOldestItemLocked_RefinesItemsOfOtherAccounts()
    {
        (string, string?)[] configuration = [("Billing:LockTimeout", "00:00:00.100"), ("Database:MaxRetryDelay", "00:00:00.010")];
        await using var api = await StartWithCreditsAsync(100, configuration: configuration);
        await using var otherApi = await StartWithCreditsAsync(100, api, configuration);
        var (lockedDevice, _, lockedItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        await using (await new DatabaseAdministration(connectionString).LockCreditBalanceAsync(lockedDevice.AccountId))
        {
            foreach (var instance in (ApiHost[])[api, otherApi])
            {
                Assert.True((await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(instance))).IsLockTimeout());
            }

            Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
            Assert.Equal(RawText, (await ReadItemAsync(api, lockedItemId)).Name);
        }

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal("Hafermilch", (await ReadItemAsync(api, lockedItemId)).Name);
        Assert.Equal(2, api.AiProvider.Requests.Count);
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, lockedDevice.AccountId));
    }

    [Fact]
    public async Task RunAsync_BalanceOfDueOrdersLocked_RefinesItemsOfOtherAccounts()
    {
        await using var api = await StartWithCreditsAsync(
            100,
            configuration: [("Billing:LockTimeout", "00:00:00.100"), ("Database:MaxRetryDelay", "00:00:00.010")]
        );
        var (lockedDevice, lockedListId, lockedItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.AddRawItemAsync(api, lockedDevice, lockedListId);
        await ItemRefinementSteps.RunAsync(api);
        await ChangeItemAsync(api, lockedDevice, lockedListId, lockedItemId, "listDeleted");
        api.TimeProvider.Advance(RetryDelays[0]);
        var (_, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        await using (await new DatabaseAdministration(connectionString).LockCreditBalanceAsync(lockedDevice.AccountId))
        {
            Assert.True((await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api))).IsLockTimeout());
        }

        var item = await ReadItemAsync(api, itemId);
        var openOrders = await ItemRefinementSteps.ReadRefinementsAsync(api);
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal("Hafermilch", item.Name);
        Assert.Equal(2, openOrders.Count);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((2, 2), await ItemRefinementSteps.CountOrderBookingsAsync(api, lockedDevice.AccountId));
    }

    [Theory]
    [InlineData("usable")]
    [InlineData("unusable")]
    [InlineData("outage")]
    public async Task RunAsync_ClaimLostDuringCall_LateAnswerChangesNothing(string lateOutcome)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        // Its clock stands still, so the call does not reach its time limit when the claim ends
        await using var stuckApi = await ApiHost.StartAsync(connectionString);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var lateAnswer = stuckApi.AiProvider.HoldAnswer();
        var lateRun = ItemRefinementSteps.RunAsync(stuckApi);
        await lateAnswer.WaitForCallAsync();
        await ItemRefinementSteps.RunAsync(api);
        var callsWhileClaimed = api.AiProvider.Requests.Count;
        api.TimeProvider.Advance(ClaimDuration);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();

        lateAnswer.Release(
            lateOutcome switch
            {
                "usable" => AiProviderHttpMessageHandler.CreateText(ThreeArticles),
                "unusable" => AiProviderHttpMessageHandler.CreateText("no result"),
                _ => AiProviderHttpMessageHandler.CreateOutage(),
            }
        );
        await WaitForAsync(lateRun);
        var itemAfterLateAnswer = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId));
        answer.Release(AiProviderHttpMessageHandler.CreateText(OneArticle));
        await WaitForAsync(run);

        Assert.Equal(0, callsWhileClaimed);
        Assert.Equal((RawText, true), (itemAfterLateAnswer.Name, itemAfterLateAnswer.AiPending));
        Assert.Equal("Hafermilch", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId)).Name);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        var usages = await ItemRefinementSteps.ReadUsagesAsync(api);
        Assert.Equal(lateOutcome == "outage" ? 1 : 2, usages.Count);
        Assert.Single(usages.Select(usage => usage.OrderId).Distinct());
    }

    [Fact]
    public async Task RunAsync_ClaimLostBeforeReadingItem_KeepsDebitOfDeliveredResult()
    {
        var claim = new HeldRefinementClaim();
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var stuckApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, interceptor: claim);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        api.TimeProvider.Advance(RetryDelays[0]);
        var lateRun = ItemRefinementSteps.RunAsync(stuckApi);
        await claim.WaitForClaimAsync();

        api.TimeProvider.Advance(ClaimDuration);
        api.AiProvider.AnswerWithText(ThreeArticles);
        await ItemRefinementSteps.RunAsync(api);
        claim.Release();
        await WaitForAsync(lateRun);

        Assert.Empty(stuckApi.AiProvider.Requests);
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_InstanceEndsDuringCall_OtherFinishesWithoutSecondDebit()
    {
        // The database keeps microseconds, the clock counts tenths of them: the claim has to be found again anyway
        var timeProvider = new FakeTimeProvider(ApiHost.ClockStart.AddTicks(7));
        await using var api = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider);
        await using var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        using var cancellation = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        var run = ItemRefinementSteps.RunAsync(api, cancellation.Token);
        await answer.WaitForCallAsync();
        await cancellation.CancelAsync();
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => run);
        otherApi.AiProvider.AnswerWithText(ThreeArticles);

        await ItemRefinementSteps.RunAsync(otherApi);
        var callsWhileClaimed = otherApi.AiProvider.Requests.Count;
        timeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(otherApi);

        Assert.Equal(0, callsWhileClaimed);
        Assert.Single(otherApi.AiProvider.Requests);
        Assert.Equal(ThreeNames, (await ShoppingListQueries.ReadItemsAsync(api, listId)).Select(item => item.Name));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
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

    [Fact]
    public async Task RunAsync_CancelledAfterAnswer_KeepsUsage()
    {
        using var cancellation = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        await using var api = await ApiHost.StartAsync(
            connectionString,
            interceptor: new InterruptedInsert("ai.usages") { BeforeInsert = cancellation.CancelAsync }
        );
        await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);

        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => ItemRefinementSteps.RunAsync(api, cancellation.Token));

        Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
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
        Assert.Equal(isOnlyMarkedForDeletion ? (1, 1) : (0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, creator.AccountId));
    }

    [Fact]
    public async Task RunAsync_CreatorDeletesAccountDuringCall_DiscardsResult()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (creator, _, listId, _) = await CreateRawItemOfMemberAsync(api);
        api.AiProvider.Answer = async (_, _) =>
        {
            Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(creator.AuthUserId));
            return AiProviderHttpMessageHandler.CreateText(ThreeArticles);
        };

        await ItemRefinementSteps.RunAsync(api);

        var item = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId));
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Single(api.AiProvider.Requests);
        Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
    }

    [Fact]
    public async Task DeleteMe_AfterRefinement_KeepsUsageWithoutDebit()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var (device, _, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(OneArticle);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(device.AuthUserId));

        Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
        var credits = await CreditQueries.ReadAsync(api, device.AccountId);
        Assert.Equal(0, credits.BalanceRowCount);
        Assert.Empty(credits.Bookings);
    }

    [Fact]
    public async Task RunAsync_StartMeetsAccountDeletion_ClearsMarkerWithoutCall()
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var (creator, _, _, itemId) = await CreateRawItemOfMemberAsync(api);
        Task run;
        await using (var deletion = await administration.BeginUserDeletionAsync(creator.AccountId))
        {
            run = ItemRefinementSteps.RunAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            await deletion.CommitAsync();
        }

        await run;

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Empty(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task RunAsync_AccountDeletedMeanwhile_LeavesNothing(bool isReversing)
    {
        var administration = new DatabaseAdministration(connectionString);
        // Without retries a deadlock between the two would fail one of them
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Database:MaxRetryCount"] = "0" });
        var (creator, _, _, itemId) = await CreateRawItemOfMemberAsync(api);
        if (isReversing)
        {
            await ItemRefinementSteps.RunAsync(api);
            api.TimeProvider.Advance(RetryDelays[0]);
        }

        api.AiProvider.AnswerWithText("no result");
        Task run;
        Task<HttpStatusCode> deletion;
        await using (await administration.LockCreditBookingsTableAsync())
        {
            run = ItemRefinementSteps.RunAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            deletion = api.DeleteMeAsync(creator.AuthUserId);
            await administration.WaitForLockWaitersAsync(2);
        }

        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        await run;
        await ItemRefinementSteps.RunAsync(api);

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal(0, (await CreditQueries.ReadAsync(api, creator.AccountId)).BalanceRowCount);
    }

    [Fact]
    public async Task RunAsync_AiOfCreatorLocked_EndsTheWaitingOfTheirItemsAndRefinesThoseOfOthers()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        var (locked, ownListId, waitingItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var checkedItemId = await ItemRefinementSteps.AddRawItemAsync(api, locked, ownListId);
        await ChangeItemAsync(api, locked, ownListId, checkedItemId, "checked");
        var aheadItemId = await ItemRefinementSteps.AddRawItemAsync(api, locked, ownListId, deviceClockAhead: TimeSpan.FromMinutes(3));
        var (other, sharedListId, otherItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await SharingSteps.AddMemberAsync(api, other, locked, sharedListId);
        await SharingSteps.AddMemberAsync(api, locked, other, ownListId);
        var otherItemIdInOwnList = await ItemRefinementSteps.AddRawItemAsync(api, other, ownListId);
        await admin.ChangeAiLockAsync(locked.AccountId, isLocked: true).SucceedAsync();
        var laterItemId = await ItemRefinementSteps.AddRawItemAsync(api, locked, sharedListId);
        Guid[] lockedItemIds = [waitingItemId, checkedItemId, aheadItemId, laterItemId];
        var rawItems = await ReadItemsAsync(api, lockedItemIds);

        await ItemRefinementSteps.RunAsync(api);

        Assert.All(rawItems.Zip(await ReadItemsAsync(api, lockedItemIds)), items => AssertKeptWithoutMarker(items.First, items.Second));
        Assert.All(await ReadItemsAsync(api, otherItemId, otherItemIdInOwnList), item => Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending)));
        Assert.Equal(2, api.AiProvider.Requests.Count);
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, locked.AccountId));
        Assert.Equal((2, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, other.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_AiLockLiftedBeforeAnyRun_RefinesOnlyWhatArrivesAfterwards()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        var (device, listId, earlierItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var itemIdDuringTheLock = await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        var laterItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        var enteredOfflineItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId, deviceClockAhead: TimeSpan.FromSeconds(-30));

        await ItemRefinementSteps.RunAsync(api);

        Assert.All(await ReadItemsAsync(api, earlierItemId, itemIdDuringTheLock), item => Assert.Equal((RawText, false), (item.Name, item.AiPending)));
        Assert.All(await ReadItemsAsync(api, laterItemId, enteredOfflineItemId), item => Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending)));
        Assert.Equal((2, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AccountOfCreatorLocked_EndsTheWaitingWithoutAnOrder()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var rawItem = await ReadItemAsync(api, itemId);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await ItemRefinementSteps.RunAsync(api);

        AssertKeptWithoutMarker(rawItem, await ReadItemAsync(api, itemId));
        Assert.Empty(api.AiProvider.Requests);
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_AccountLockLiftedBeforeAnyRun_RefinesOnlyWhatArrivesAfterwards()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        var (device, listId, earlierItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        var laterItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(
            [(RawText, false), ("Hafermilch", false)],
            (await ReadItemsAsync(api, earlierItemId, laterItemId)).Select(item => (item.Name, item.AiPending))
        );
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AccountLockedDuringCall_EndsTheOrderNormally()
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        answer.Release(AiProviderHttpMessageHandler.CreateText(OneArticle));
        await run;

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AiLockedWithoutCover_EndsTheWaiting()
    {
        await using var api = await StartWithCreditsAsync(0);
        var admin = await SignInAdminAsync(api);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        var rawItem = await ReadItemAsync(api, itemId);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await ItemRefinementSteps.RunAsync(api);

        Assert.True(rawItem.AiPending);
        AssertKeptWithoutMarker(rawItem, await ReadItemAsync(api, itemId));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task RunAsync_AnotherAccountPays_OnlyTheLockOfTheCreatorCounts(bool isCreatorLocked)
    {
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        var (payer, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, 1);
        var listId = await SharedSubscriptionSteps.CreateListAsync(api, members[0]);
        var itemId = await ItemRefinementSteps.AddRawItemAsync(api, members[0], listId);
        await admin.ChangeAiLockAsync((isCreatorLocked ? members[0] : payer).AccountId, isLocked: true).SucceedAsync();

        await ItemRefinementSteps.RunAsync(api);

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((isCreatorLocked ? RawText : "Hafermilch", false), (item.Name, item.AiPending));
        Assert.Equal((isCreatorLocked ? 0 : 1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, members[0].AccountId));
    }

    // Only with another payer: the debit locks the paying account, not the creator
    [Fact]
    public async Task RunAsync_AiLockedWhileTheStartWaits_BooksNothingAndEndsTheWaiting()
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await SharedSubscriptionSteps.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (payer, members) = await SharedSubscriptionSteps.SignInSharedAsync(api, 1);
        var listId = await SharedSubscriptionSteps.CreateListAsync(api, members[0]);
        var itemId = await ItemRefinementSteps.AddRawItemAsync(api, members[0], listId);
        Task run;
        await using (await administration.LockCreditBalanceAsync(payer.AccountId))
        {
            run = ItemRefinementSteps.RunAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            await admin.ChangeAiLockAsync(members[0].AccountId, isLocked: true).SucceedAsync();
        }

        await run;

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((RawText, false), (item.Name, item.AiPending));
        Assert.Empty(api.AiProvider.Requests);
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task RunAsync_AiLockedDuringCall_EndsTheOrderNormally(bool isCheckedMeanwhile)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        if (isCheckedMeanwhile)
        {
            await ChangeItemAsync(api, device, listId, itemId, "checked");
        }

        answer.Release(AiProviderHttpMessageHandler.CreateText(OneArticle));
        await run;

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((isCheckedMeanwhile ? RawText : "Hafermilch", false), (item.Name, item.AiPending));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_AiLockedWhileRetrying_EndsTheOrderNormally()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        await ItemRefinementSteps.RunAsync(api);
        var itemBeforeRetry = await ReadItemAsync(api, itemId);
        api.AiProvider.AnswerWithText(OneArticle);
        api.TimeProvider.Advance(RetryDelays[0]);

        await ItemRefinementSteps.RunAsync(api);

        var item = await ReadItemAsync(api, itemId);
        Assert.True(itemBeforeRetry.AiPending);
        Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_TwoInstancesAfterAiLock_EndTheWaitingOfEveryItemOnce()
    {
        const int itemCount = 20;
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, aiProvider: api.AiProvider);
        var admin = await SignInAdminAsync(api);
        var (device, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        for (var index = 1; index < itemCount; index++)
        {
            await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        }

        var versionBefore = (await ShoppingListQueries.ReadItemsAsync(api, listId)).Max(item => item.Version);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await Task.WhenAll(
            ItemRefinementSteps.RunAsync(api),
            ItemRefinementSteps.RunAsync(api),
            ItemRefinementSteps.RunAsync(otherApi),
            ItemRefinementSteps.RunAsync(otherApi)
        );

        var items = await ShoppingListQueries.ReadItemsAsync(api, listId);
        Assert.All(items, item => Assert.False(item.AiPending));
        Assert.Equal(Enumerable.Range(1, itemCount).Select(offset => versionBefore + offset), items.Select(item => item.Version).Order());
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Empty(api.AiProvider.Requests);
    }

    [Fact]
    public async Task RunAsync_ListHeldAfterAiLock_EndsTheWaitingOnceTheClaimIsOver()
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:00.200", ["Database:MaxRetryCount"] = "0" }
        );
        var admin = await SignInAdminAsync(api);
        var (device, listId, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        await using (await administration.LockScopeRowAsync(listId))
        {
            await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api));
        }

        var itemBeforeRetry = await ReadItemAsync(api, itemId);
        api.TimeProvider.Advance(ClaimDuration);

        await ItemRefinementSteps.RunAsync(api);

        Assert.True(itemBeforeRetry.AiPending);
        AssertKeptWithoutMarker(itemBeforeRetry, await ReadItemAsync(api, itemId));
    }

    [Fact]
    public async Task RunAsync_AiLocksAndDeletionAtTheSameTime_EndWithoutDeadlock()
    {
        const int roundCount = 10;
        // Without retries a deadlock would fail one of the requests or runs
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Database:MaxRetryCount"] = "0" });
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        for (var round = 0; round < roundCount; round++)
        {
            var (staying, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
            var (leaving, _, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
            await SharingSteps.AddMemberAsync(api, staying, leaving, listId);
            await ItemRefinementSteps.AddRawItemAsync(api, leaving, listId);
            foreach (var device in (SyncTestDevice[])[staying, leaving])
            {
                await new DatabaseAdministration(connectionString).SetAdminAccessAsync(device.AccountId, hasAdminAccess: true);
            }

            await Task.WhenAll(
                staying.ChangeAiLockAsync(leaving.AccountId, isLocked: true).SucceedAsync(),
                leaving.ChangeAiLockAsync(staying.AccountId, isLocked: true).SucceedAsync(),
                ItemRefinementSteps.RunAsync(api),
                ItemRefinementSteps.RunAsync(api)
            );
            var lift = admin.ChangeAiLockAsync(leaving.AccountId, isLocked: false);
            var deletion = api.DeleteMeAsync(leaving.AuthUserId);
            await Task.WhenAll(lift, deletion, ItemRefinementSteps.RunAsync(api), ItemRefinementSteps.RunAsync(api));

            Assert.Contains((await lift).StatusCode, (HttpStatusCode[])[HttpStatusCode.OK, HttpStatusCode.NotFound]);
            Assert.Equal(HttpStatusCode.NoContent, await deletion);
        }

        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_AiPaused_KeepsItemsWaitingAndRefinesThemOnceItStartsAgain()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        var (device, listId, earlierItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        var laterItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        var versions = (await ReadItemsAsync(api, earlierItemId, laterItemId)).Select(item => item.Version).ToList();
        api.TimeProvider.Advance(TimeSpan.FromDays(400));

        await ItemRefinementSteps.RunAsync(api);
        var itemsDuringThePause = await ReadItemsAsync(api, earlierItemId, laterItemId);
        var bookingsDuringThePause = await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId);
        var callsDuringThePause = api.AiProvider.Requests.Count;
        await admin.ChangeAiPauseAsync(isPaused: false).SucceedAsync();
        await ItemRefinementSteps.RunAsync(api);

        Assert.All(itemsDuringThePause, item => Assert.Equal((RawText, true), (item.Name, item.AiPending)));
        Assert.Equal(versions, itemsDuringThePause.Select(item => item.Version));
        Assert.Equal((0, (0, 0)), (callsDuringThePause, bookingsDuringThePause));
        Assert.All(await ReadItemsAsync(api, earlierItemId, laterItemId), item => Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending)));
        Assert.Equal(2, api.AiProvider.Requests.Count);
        Assert.Equal((2, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AiLockSetAndLiftedDuringThePause_RefinesOnlyWhatArrivesAfterwards()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        var admin = await SignInAdminAsync(api);
        var (device, listId, earlierItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        await ItemRefinementSteps.RunAsync(api);
        var lockedItem = await ReadItemAsync(api, earlierItemId);
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        var laterItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        await ItemRefinementSteps.RunAsync(api);
        var waitingItem = await ReadItemAsync(api, laterItemId);
        await admin.ChangeAiPauseAsync(isPaused: false).SucceedAsync();

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal((false, true), (lockedItem.AiPending, waitingItem.AiPending));
        Assert.Equal(
            [(RawText, false), ("Hafermilch", false)],
            (await ReadItemsAsync(api, earlierItemId, laterItemId)).Select(item => (item.Name, item.AiPending))
        );
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AiPausedWhileTheStartWaits_BooksNothingAndKeepsTheItemWaiting()
    {
        var administration = new DatabaseAdministration(connectionString);
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        Task run;
        await using (await administration.LockCreditBalanceAsync(device.AccountId))
        {
            run = ItemRefinementSteps.RunAsync(api);
            await administration.WaitForLockWaitersAsync(1);
            await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        }

        await WaitForAsync(run);

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal((RawText, true), (item.Name, item.AiPending));
        Assert.Empty(api.AiProvider.Requests);
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
    }

    [Fact]
    public async Task RunAsync_AiPausedDuringCall_EndsTheOrderNormally()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var answer = api.AiProvider.HoldAnswer();
        var run = ItemRefinementSteps.RunAsync(api);
        await answer.WaitForCallAsync();
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();

        answer.Release(AiProviderHttpMessageHandler.CreateText(OneArticle));
        await run;

        var item = await ReadItemAsync(api, itemId);
        Assert.Equal(("Hafermilch", false), (item.Name, item.AiPending));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AiPausedWhileRetrying_EndsTheOrderNormallyAndStartsNoOther()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, listId, startedItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        var waitingItemId = await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        api.AiProvider.AnswerWithText(OneArticle);
        api.TimeProvider.Advance(RetryDelays[0]);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(
            [("Hafermilch", false), (RawText, true)],
            (await ReadItemsAsync(api, startedItemId, waitingItemId)).Select(item => (item.Name, item.AiPending))
        );
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Fact]
    public async Task RunAsync_AiPausedOnAnotherInstance_StartsNothingAlsoAfterARestart()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AiProvider.AnswerWithText(OneArticle);
        Guid itemId;
        await using (var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider))
        {
            (_, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(otherApi);
            await (await SignInAdminAsync(otherApi)).ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        }

        await ItemRefinementSteps.RunAsync(api);
        await using var restartedApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, aiProvider: api.AiProvider);
        await ItemRefinementSteps.RunAsync(restartedApi);

        Assert.True((await ReadItemAsync(api, itemId)).AiPending);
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
    public async Task ExecuteAsync_GrantWhileRunning_RefinesWaitingItem()
    {
        await using var api = await StartWithCreditsAsync(0, configuration: ("ItemRefinement:Enabled", "true"));
        api.AiProvider.AnswerWithText(OneArticle);
        var (device, _, itemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var (otherDevice, _, otherItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await CreditSteps.GrantAsync(api, otherDevice.AccountId, "grant", 1);
        await AdvanceUntilAsync(api, async () => !(await ReadItemAsync(api, otherItemId)).AiPending);
        var itemWithoutCover = await ReadItemAsync(api, itemId);

        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 1);

        await AdvanceUntilAsync(api, async () => !(await ReadItemAsync(api, itemId)).AiPending);
        Assert.True(itemWithoutCover.AiPending);
        Assert.Equal("Hafermilch", (await ReadItemAsync(api, itemId)).Name);
    }

    [Fact]
    public async Task ExecuteAsync_DatabaseDisturbed_LogsAndRefinesLater()
    {
        var administration = new DatabaseAdministration(connectionString);
        var interruption = new LogRecordSignal("ItemRefinementInterrupted");
        await using var api = await StartWithServiceAsync(timeProvider: null, ThreeArticles, interruption);
        await administration.FailWritesOfItemAsync("Bananen", DiskFull);
        var (_, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        await AdvanceUntilClaimedAsync(api);
        await api.WaitUntilAsync(() => Task.FromResult(interruption.IsRaised), TimeSpan.Zero);

        await administration.StopFailingWritesAsync();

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

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static async Task<ShoppingListItem> ReadItemAsync(ApiHost api, Guid itemId) =>
        Assert.IsType<ShoppingListItem>(await ShoppingListQueries.ReadItemAsync(api, itemId));

    private static Task<ShoppingListItem[]> ReadItemsAsync(ApiHost api, params Guid[] itemIds) =>
        Task.WhenAll(itemIds.Select(itemId => ReadItemAsync(api, itemId)));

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
            "listDeleted" => device.SyncShoppingAsync(device.DeleteList(listId, api.TimeProvider.GetUtcNow())),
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

    private static async Task<(SyncTestDevice Creator, Guid CreatorMemberId, Guid ListId, Guid ItemId)> CreateRawItemOfMemberAsync(ApiHost api)
    {
        var owner = await SyncTestDevice.SignInAsync(api);
        var listId = await SharedSubscriptionSteps.CreateListAsync(api, owner);
        var creator = await SyncTestDevice.SignInAsync(api);
        var creatorMemberId = await SharingSteps.AddMemberAsync(api, owner, creator, listId);
        return (creator, creatorMemberId, listId, await ItemRefinementSteps.AddRawItemAsync(api, creator, listId));
    }

    private Task<ApiHost> StartWithCreditsAsync(int startingCredits, ApiHost? otherApi = null, params (string Key, string? Value)[] configuration)
    {
        var values = configuration.ToDictionary();
        values["Billing:Defaults"] = BillingDefaultsJson.With($$"""{"StartingCredits":{{startingCredits}},"RefineShoppingListItemPrice":{{Price}}}""");
        return ApiHost.StartAsync(connectionString, values, timeProvider: otherApi?.TimeProvider, aiProvider: otherApi?.AiProvider);
    }

    private Task<ApiHost> StartWithServiceAsync(FakeTimeProvider? timeProvider, string answer, ICollection<LogRecord>? logRecords = null)
    {
        var aiProvider = new AiProviderHttpMessageHandler();
        aiProvider.AnswerWithText(answer);
        return ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["ItemRefinement:Enabled"] = "true", ["Database:MaxRetryDelay"] = "00:00:00.010" },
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
        api.WaitUntilAsync(condition, TimeSpan.FromSeconds(5));

    private sealed record SyncedItem(string Name, decimal? Quantity, string? Unit, string Category, string Language, bool AiPending);
}
