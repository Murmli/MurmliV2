using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.SyncSimulation;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncSimulationEnvironmentTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>, IAsyncLifetime
{
    private SyncSimulationEnvironment environment = null!;

    public async ValueTask InitializeAsync() =>
        environment = await SyncSimulationEnvironment.StartAsync(postgres.CreateDatabaseConnectionString());

    public async ValueTask DisposeAsync()
    {
        if (environment is not null)
        {
            await environment.DisposeAsync();
        }
    }

    [Fact(Explicit = true)]
    public async Task ServeEnvironment_UntilCancelled_KeepsRunning()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        // dotnet test shows ITestOutputHelper output only after the test ends, also with --show-live-output on
        Console.WriteLine($"export SYNC_SIMULATION_API_URLS={string.Join(',', environment.ApiUrls)}");
        Console.WriteLine($"export SYNC_SIMULATION_CONTROL_URL={environment.Control.Url}");
        try
        {
            await Task.Delay(Timeout.InfiniteTimeSpan, cancellationToken);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { }
    }

    [Fact]
    public async Task SnapshotsRestore_AfterLaterChanges_ReturnsSnapshotStateWithNewDatabaseIdentity()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);
        var now = DateTimeOffset.FromUnixTimeMilliseconds((await GetEnvironmentAsync()).GetProperty("serverTime").GetInt64());
        var keptNoteId = Guid.NewGuid();
        var lostNoteId = Guid.NewGuid();
        var laterNoteId = Guid.NewGuid();
        await phone.ApplyAllAsync(phone.CreateNote(keptNoteId, now, "kept"));
        Assert.Equal([keptNoteId], Assert.Single((await tablet.SyncAsync()).Scopes).Records.Select(record => record.Id));
        var identityBefore = (await GetEnvironmentAsync()).GetProperty("databaseIdentity").GetGuid();

        using (var snapshotResponse = await environment.Control.HttpClient.PostAsync("/snapshots/before", content: null, cancellationToken))
        {
            Assert.Equal(HttpStatusCode.NoContent, snapshotResponse.StatusCode);
        }

        await phone.ApplyAllAsync(phone.CreateNote(lostNoteId, now, "lost"));
        using (var restoreResponse = await environment.Control.HttpClient.PostAsync("/snapshots/before/restore", content: null, cancellationToken))
        {
            Assert.Equal(HttpStatusCode.NoContent, restoreResponse.StatusCode);
        }

        var identityAfter = (await GetEnvironmentAsync()).GetProperty("databaseIdentity").GetGuid();
        Assert.NotEqual(identityBefore, identityAfter);
        await tablet.ApplyAllAsync(tablet.CreateNote(laterNoteId, now, "later"));
        var response = await phone.SyncAsync();
        var block = Assert.Single(response.Scopes);
        Assert.True(block.FullState);
        Assert.True(response.CoversAllScopes);
        Assert.Equal(new[] { keptNoteId, laterNoteId }.Order(), block.Records.Select(record => record.Id).Order());
        Assert.Equal(identityAfter, SyncTokenFormat.Decode(response.Token).DatabaseIdentity);
    }

    [Fact]
    public async Task ServerWrites_OnBehalfOfAccount_ReachDevicesOfBothInstances()
    {
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);
        await tablet.SyncAsync();
        var noteId = Guid.NewGuid();
        var setFieldsRequest = CreateNoteWriteRequest(phone, noteId);
        setFieldsRequest["command"]!["kind"] = "setFields";
        setFieldsRequest["command"]!["fields"] = SyncTestCommands.TitleFields("changed");

        var createResult = await PostServerWriteAsync(CreateNoteWriteRequest(phone, noteId));
        var setFieldsResult = await PostServerWriteAsync(setFieldsRequest);
        var tabletResponse = await tablet.SyncAsync();

        var applied = new SyncSimulationServerWriteResponse("applied", null, null);
        Assert.Equal((applied, applied), (createResult, setFieldsResult));
        var block = Assert.Single(tabletResponse.Scopes);
        Assert.False(block.FullState);
        var record = Assert.Single(block.Records);
        Assert.Equal((noteId, "changed"), (record.Id, record.Fields.GetProperty("title").GetString()));
    }

    [Fact]
    public async Task ServerWrites_InSharedScope_FillChangedByWithSubjectsEntry()
    {
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);
        var boardId = Guid.NewGuid();
        await phone.ApplyAllAsync(phone.CreateBoard(boardId, environment.Apis[0].TimeProvider.GetUtcNow(), "board"));
        await tablet.SyncAllAsync();
        var ownerEntryId = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(environment.Apis[0], boardId)).Id;
        var cardId = Guid.NewGuid();

        var result = await PostServerWriteAsync(
            CreateServerWriteRequest(phone, boardId, TestCardType.DataTypeName, cardId, new JsonObject { ["text"] = "server" })
        );
        var tabletResponse = await tablet.SyncAllAsync();

        Assert.Equal(new SyncSimulationServerWriteResponse("applied", null, null), result);
        var block = Assert.Single(tabletResponse.Scopes, block => block.ScopeId == boardId);
        Assert.False(block.FullState);
        var record = Assert.Single(block.Records);
        Assert.Equal(
            (cardId, "server", (Guid?)ownerEntryId),
            (record.Id, record.Fields.GetProperty("text").GetString(), record.Fields.GetProperty("changedBy").Deserialize<Guid?>())
        );
    }

    [Fact]
    public async Task ServerWrites_DeleteWithoutFields_ReachesDevicesAsDeletion()
    {
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);
        var noteId = Guid.NewGuid();
        await PostServerWriteAsync(CreateNoteWriteRequest(phone, noteId));
        await tablet.SyncAsync();
        var deleteRequest = CreateNoteWriteRequest(phone, noteId);
        deleteRequest["command"]!["kind"] = "delete";
        deleteRequest["command"]!.AsObject().Remove("fields");

        var result = await PostServerWriteAsync(deleteRequest);
        var tabletResponse = await tablet.SyncAsync();

        Assert.Equal(new SyncSimulationServerWriteResponse("applied", null, null), result);
        var block = Assert.Single(tabletResponse.Scopes);
        Assert.Empty(block.Records);
        Assert.Equal([new SyncDeletedRecord(TestNoteType.DataTypeName, noteId)], block.DeletedRecords);
    }

    [Fact]
    public async Task ServerWrites_UnknownKind_ReturnsRejectedInvalid()
    {
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var request = CreateNoteWriteRequest(phone, Guid.NewGuid());
        request["command"]!["kind"] = "move";

        var result = await PostServerWriteAsync(request);

        Assert.Equal(new SyncSimulationServerWriteResponse("rejected", "invalid", null), result);
    }

    [Theory]
    [InlineData("subjectMissing", HttpStatusCode.BadRequest)]
    [InlineData("commandMissing", HttpStatusCode.BadRequest)]
    [InlineData("kindMissing", HttpStatusCode.BadRequest)]
    [InlineData("scopeIdMissing", HttpStatusCode.BadRequest)]
    [InlineData("dataTypeMissing", HttpStatusCode.BadRequest)]
    [InlineData("recordIdMissing", HttpStatusCode.BadRequest)]
    [InlineData("unknownSubject", HttpStatusCode.NotFound)]
    public async Task ServerWrites_IncompleteRequestOrUnknownSubject_ReturnsClientError(string scenario, HttpStatusCode expectedStatus)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var request = CreateNoteWriteRequest(phone, Guid.NewGuid());
        switch (scenario)
        {
            case "subjectMissing":
                request.Remove("subject");
                break;
            case "commandMissing":
                request.Remove("command");
                break;
            case "kindMissing":
                request["command"]!.AsObject().Remove("kind");
                break;
            case "scopeIdMissing":
                request["command"]!.AsObject().Remove("scopeId");
                break;
            case "dataTypeMissing":
                request["command"]!.AsObject().Remove("dataType");
                break;
            case "recordIdMissing":
                request["command"]!.AsObject().Remove("recordId");
                break;
            case "unknownSubject":
                request["subject"] = SyncTestDevice.CreateAuthUserId();
                break;
            default:
                throw new ArgumentOutOfRangeException(nameof(scenario), scenario, null);
        }

        using var response = await environment.Control.HttpClient.PostAsJsonAsync("/server-writes", request, cancellationToken);

        Assert.Equal(expectedStatus, response.StatusCode);
        Assert.Empty(await response.Content.ReadAsStringAsync(cancellationToken));
    }

    [Fact]
    public async Task AiProvider_TwoArticles_ReachDeviceOfOtherInstanceOnceRefinementRuns()
    {
        var (phone, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);
        var itemsBefore = GetItems(await tablet.SyncShoppingAsync(), listId);

        await PostControlAsync(
            "/ai-provider",
            """
            {"outcome":"articles","articles":[
                {"name":"Bananen","quantity":3,"unit":"piece","category":"fruits"},
                {"name":"Brot","quantity":null,"unit":null,"category":"bakery"}
            ]}
            """
        );
        await PostControlAsync("/item-refinement");
        var itemsAfter = GetItems(await tablet.SyncShoppingAsync(), listId);

        Assert.Equal([(ItemRefinementSteps.RawText, true)], itemsBefore);
        Assert.Equal([("Bananen", false), ("Brot", false)], itemsAfter);
    }

    [Theory]
    [InlineData("""{"outcome":"articles","articles":[{"name":"Bananen","quantity":null,"unit":null,"category":"fruits"}]}""", "Bananen")]
    [InlineData("""{"outcome":"unusable"}""", ItemRefinementSteps.RawText)]
    public async Task AiProvider_OutageEnds_NextRetryUsesNewOutcome(string outcomeAfterOutage, string expectedName)
    {
        var (phone, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(environment.Apis[0]);
        await PostControlAsync("/ai-provider", """{"outcome":"outage"}""");
        await PostControlAsync("/item-refinement");
        var itemsDuringOutage = GetItems(await phone.OtherDevice().SyncShoppingAsync(), listId);

        await PostControlAsync("/ai-provider", outcomeAfterOutage);
        await PostControlAsync("/clock", """{"advanceMilliseconds":30000}""", HttpStatusCode.OK);
        await PostControlAsync("/item-refinement");
        var itemsAfterOutage = GetItems(await phone.OtherDevice().SyncShoppingAsync(), listId);

        Assert.Equal([(ItemRefinementSteps.RawText, true)], itemsDuringOutage);
        Assert.Equal([(expectedName, false)], itemsAfterOutage);
    }

    [Theory]
    [InlineData("{}")]
    [InlineData("""{"outcome":"other"}""")]
    [InlineData("""{"outcome":"articles"}""")]
    [InlineData("""{"outcome":"articles","articles":[]}""")]
    [InlineData("""{"outcome":"articles","articles":"Brot"}""")]
    [InlineData("""{"outcome":"unusable","articles":[{}]}""")]
    [InlineData("""{"outcome":"outage","articles":[{}]}""")]
    public Task AiProvider_InvalidBody_ReturnsBadRequest(string body) => PostControlAsync("/ai-provider", body, HttpStatusCode.BadRequest);

    [Fact]
    public async Task Credits_GrantToAccountWithoutCover_LetsNextRunRefineWaitingItem()
    {
        var (phone, listId, _) = await ItemRefinementSteps.CreateRawItemAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);
        await PostControlAsync(
            "/ai-provider",
            """{"outcome":"articles","articles":[{"name":"Brot","quantity":null,"unit":null,"category":"bakery"}]}"""
        );
        await PostControlAsync("/item-refinement");
        await ItemRefinementSteps.AddRawItemAsync(environment.Apis[0], phone, listId);
        await PostControlAsync("/item-refinement");
        var itemsWithoutCover = GetItems(await tablet.SyncShoppingAsync(), listId);

        await PostControlAsync("/credits", $$"""{"subject":"{{phone.AuthUserId}}","amount":1}""");
        await PostControlAsync("/item-refinement");
        var itemsChangedByGrant = GetItems(await tablet.SyncShoppingAsync(), listId);

        Assert.Equal([(ItemRefinementSteps.RawText, true), ("Brot", false)], itemsWithoutCover);
        Assert.Equal([("Brot", false)], itemsChangedByGrant);
    }

    [Theory]
    [InlineData("""{"amount":1}""", HttpStatusCode.BadRequest)]
    [InlineData("""{"subject":"unknown"}""", HttpStatusCode.BadRequest)]
    [InlineData("""{"subject":"unknown","amount":0}""", HttpStatusCode.BadRequest)]
    [InlineData("""{"subject":"unknown","amount":1}""", HttpStatusCode.NotFound)]
    public Task Credits_InvalidBodyOrUnknownSubject_ReturnsClientError(string body, HttpStatusCode expectedStatus) =>
        PostControlAsync("/credits", body, expectedStatus);

    [Fact]
    public async Task Subscription_SharedWithAMember_PaysTheRefinementsOfBothUntilTheCoverIsMissing()
    {
        var (payer, payerListId, _) = await ItemRefinementSteps.CreateRawItemAsync(environment.Apis[0]);
        var (member, memberListId, _) = await ItemRefinementSteps.CreateRawItemAsync(environment.Apis[1]);
        await PostControlAsync("/subscription", $$"""{"subject":"{{payer.AuthUserId}}"}""");
        await RevenueCatSteps.RefreshAsync(environment.Apis[0], payer.AuthUserId);
        await SharedSubscriptionSteps.AddMemberAsync(payer, member);
        await PostControlAsync(
            "/ai-provider",
            """{"outcome":"articles","articles":[{"name":"Brot","quantity":null,"unit":null,"category":"bakery"}]}"""
        );

        await PostControlAsync("/item-refinement");
        await ItemRefinementSteps.AddRawItemAsync(environment.Apis[1], member, memberListId);
        await PostControlAsync("/item-refinement");

        var overview = await payer.ReadSharedSubscriptionOverviewAsync();
        Assert.Equal((50, 50), (overview.OwnUsagePercent, Assert.Single(overview.Members).UsagePercent));
        Assert.Equal([("Brot", false)], GetItems(await payer.OtherDevice().SyncShoppingAsync(), payerListId));
        Assert.Equal([(ItemRefinementSteps.RawText, true), ("Brot", false)], GetItems(await member.OtherDevice().SyncShoppingAsync(), memberListId));

        await PostControlAsync("/credits", $$"""{"subject":"{{payer.AuthUserId}}","amount":1}""");
        await PostControlAsync("/item-refinement");

        Assert.Equal([("Brot", false), ("Brot", false)], GetItems(await member.OtherDevice().SyncShoppingAsync(), memberListId));
    }

    [Theory]
    [InlineData("{}", HttpStatusCode.BadRequest)]
    [InlineData("""{"subject":"unknown"}""", HttpStatusCode.NotFound)]
    public Task Subscription_InvalidBodyOrUnknownSubject_ReturnsClientError(string body, HttpStatusCode expectedStatus) =>
        PostControlAsync("/subscription", body, expectedStatus);

    [Fact]
    public async Task AccountAccess_WritePermissionTakenAway_AppliesToBothInstances()
    {
        var phone = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var tablet = phone.OtherDevice(environment.Apis[1]);

        await PostControlAsync(
            "/account-access",
            $$"""{"subject":"{{phone.AuthUserId}}","mayWrite":false,"mayShare":true,"mayTakeOverOwnership":true}"""
        );

        foreach (var device in new[] { phone, tablet })
        {
            var response = await device.SyncAsync(device.CreateNote(Guid.NewGuid(), environment.Apis[0].TimeProvider.GetUtcNow(), "note"));
            Assert.Equal("accountMayNotWrite", Assert.Single(response.Results).Reason);
        }
    }

    [Theory]
    [InlineData("""{"mayWrite":true,"mayShare":true,"mayTakeOverOwnership":true}""", HttpStatusCode.BadRequest)]
    [InlineData("""{"subject":"unknown","mayWrite":true,"mayShare":true}""", HttpStatusCode.BadRequest)]
    [InlineData("""{"subject":"unknown","mayWrite":true,"mayShare":true,"mayTakeOverOwnership":true}""", HttpStatusCode.NotFound)]
    public Task AccountAccess_InvalidBodyOrUnknownSubject_ReturnsClientError(string body, HttpStatusCode expectedStatus) =>
        PostControlAsync("/account-access", body, expectedStatus);

    private async Task PostControlAsync(string path, string? body = null, HttpStatusCode expectedStatus = HttpStatusCode.NoContent)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var content = body is null ? null : new StringContent(body, Encoding.UTF8, "application/json");
        using var response = await environment.Control.HttpClient.PostAsync(path, content, cancellationToken);
        Assert.Equal(expectedStatus, response.StatusCode);
        if (expectedStatus != HttpStatusCode.OK)
        {
            Assert.Empty(await response.Content.ReadAsStringAsync(cancellationToken));
        }
    }

    private static List<(string? Name, bool AiPending)> GetItems(SyncResponse response, Guid listId) =>
        [
            .. Assert
                .Single(response.Scopes, block => block.ScopeId == listId)
                .Records.Where(record => record.DataType == SyncTestDevice.ShoppingListItemDataType)
                .Select(record => (Name: record.Fields.GetProperty("name").GetString(), record.Fields.GetProperty("aiPending").GetBoolean()))
                .OrderBy(item => item.Name, StringComparer.Ordinal),
        ];

    private static JsonObject CreateNoteWriteRequest(SyncTestDevice device, Guid noteId) =>
        CreateServerWriteRequest(device, device.PersonalScopeId, TestNoteType.DataTypeName, noteId, SyncTestCommands.TitleFields("server"));

    private static JsonObject CreateServerWriteRequest(SyncTestDevice device, Guid scopeId, string dataType, Guid recordId, JsonObject fields) =>
        new()
        {
            ["subject"] = device.AuthUserId,
            ["command"] = new JsonObject
            {
                ["kind"] = "create",
                ["scopeId"] = scopeId,
                ["dataType"] = dataType,
                ["recordId"] = recordId,
                ["fields"] = fields,
            },
        };

    private async Task<SyncSimulationServerWriteResponse> PostServerWriteAsync(JsonObject request)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var response = await environment.Control.HttpClient.PostAsJsonAsync("/server-writes", request, cancellationToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadFromJsonAsync<JsonElement>(cancellationToken);
        return new SyncSimulationServerWriteResponse(
            body.GetProperty("status").GetString()!,
            body.GetProperty("reason").GetString(),
            body.GetProperty("cause").GetString()
        );
    }

    private async Task<JsonElement> GetEnvironmentAsync() =>
        await environment.Control.HttpClient.GetFromJsonAsync<JsonElement>("/environment", TestContext.Current.CancellationToken);
}
