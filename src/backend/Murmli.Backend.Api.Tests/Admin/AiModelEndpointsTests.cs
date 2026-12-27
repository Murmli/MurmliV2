using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Ai;
using Npgsql;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Admin;

public class AiModelEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string ActionKind = AiModelSteps.ActionKind;

    private const string StartModel = ApiHost.AiProviderModel;

    private const string NewModel = "new-test-model";

    private const string OtherNewModel = "other-new-test-model";

    private const string UnknownActionKind = "actionOfANewerVersion";

    private static readonly string[] Keys = ApiHost.AiProviderApiKeys.Split(',');

    private static readonly string UsableAnswer = ItemRefinementSteps.CreateArticles(("Bananen", 3, "piece", "fruits"), ("Mehl", 500, "gram", "bakingAndCooking"));

    private static readonly Dictionary<string, string?> WithoutStartModel = new() { ["Anthropic:Model"] = "none" };

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangeModel_Accepted_IsUsedAfterTheStatedTimeAlsoOnAnotherHost()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var otherApi = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);

        using var response = await admin.ChangeModelAsync($"  {NewModel} ", StartModel);

        Assert.Equal(CreateEntry(NewModel), await AdminSettingSteps.ReadAsync<AiModelResponse>(response));
        var test = Assert.Single(api.AiProvider.Requests);
        Assert.Equal((Keys[0], HttpMethod.Post, "/v1/messages", NewModel), (test.ApiKey, test.Method, test.Path, GetModel(test)));
        var list = await admin.ReadModelsAsync();
        Assert.Equal([CreateEntry(NewModel)], list.Models);
        Assert.Equal(
            [
                new AiModelChangeResponse(
                    ActionKind,
                    CreateModel(StartModel),
                    CreateModel(NewModel),
                    api.TimeProvider.GetUtcNow().ToUnixTimeMilliseconds(),
                    admin.DisplayName
                ),
            ],
            list.Changes
        );
        Assert.Equal(NewModel, GetModel(await RefineAfterAsync(api, list.AppliesWithinSeconds)));
        Assert.Equal(NewModel, GetModel(await RefineAfterAsync(otherApi, list.AppliesWithinSeconds)));
    }

    [Fact]
    public async Task ChangeModel_ActionWithoutModel_StoresTheFirstOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString, WithoutStartModel);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        Assert.Equal([new AiModelResponse(ActionKind, Model: null)], (await admin.ReadModelsAsync()).Models);

        using var response = await admin.ChangeModelAsync(NewModel, expectedModel: null);

        Assert.Equal(CreateEntry(NewModel), await AdminSettingSteps.ReadAsync<AiModelResponse>(response));
        var list = await admin.ReadModelsAsync();
        Assert.Equal([CreateEntry(NewModel)], list.Models);
        Assert.Null(Assert.Single(list.Changes).OldModel);
        Assert.Equal(NewModel, GetModel(await RefineAfterAsync(api, list.AppliesWithinSeconds)));
    }

    // A model can answer and still not support what the action asks for, so only the entry may differ from a real request
    [Fact]
    public async Task ChangeModel_Test_SendsTheRequestOfTheActionWithAnInventedEntry()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var test = ReadBody(Assert.Single(api.AiProvider.Requests));
        var refinement = ReadBody(await RefineAfterAsync(api, (await admin.ReadModelsAsync()).AppliesWithinSeconds));
        Assert.Equal("""{"language":"de","text":"3 Bananen und 500 g Mehl"}""", (string?)test["messages"]![0]!["content"]);
        test["messages"]![0]!["content"] = refinement["messages"]![0]!["content"]!.DeepClone();
        Assert.Equal(refinement.ToJsonString(), test.ToJsonString());

        static JsonNode ReadBody(AiProviderRequest request) => JsonNode.Parse(request.Body)!;
    }

    [Fact]
    public async Task ChangeModel_Test_LeavesNoUsageNoBookingAndNoClaim()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _, _) = await ItemRefinementSteps.CreateRawItemAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Single(api.AiProvider.Requests);
        Assert.Empty(await ItemRefinementSteps.ReadUsagesAsync(api));
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, admin.AccountId));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        await ItemRefinementSteps.RunAsync(api);
        Assert.Single(await ItemRefinementSteps.ReadUsagesAsync(api));
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData("notFound", "unknownModel")]
    [InlineData("accessDenied", "forbidden")]
    [InlineData("badRequest", "requestRejected")]
    [InlineData("inputTooLarge", "requestRejected")]
    [InlineData("cutOff", "outputTruncated")]
    [InlineData("refusal", "answerUnusable")]
    [InlineData("noText", "answerUnusable")]
    [InlineData("noJson", "answerUnusable")]
    [InlineData("noArticle", "answerUnusable")]
    [InlineData("nameEmpty", "answerUnusable")]
    [InlineData("refused", "noUsableKey")]
    [InlineData("creditBalanceTooLow", "noUsableKey")]
    [InlineData("requestTimeout", null)]
    [InlineData("rateLimited", null)]
    [InlineData("overloaded", null)]
    [InlineData("connectionLost", null)]
    [InlineData("unreadableBody", null)]
    [InlineData("unexpectedException", null)]
    public async Task ChangeModel_TestNotPassed_StoresNothingAndTellsTheReason(string outcome, string? expectedReason)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.Answer = (_, _) => Task.FromResult(CreateAnswer());

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        if (expectedReason is null)
        {
            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadGateway, TestProblemTypes.AiProviderUnavailable);
        }
        else
        {
            var problem = await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.AiModelNotAccepted);
            Assert.Equal(expectedReason, problem.GetProperty("reason").GetString());
        }

        Assert.Equal(expectedReason == "noUsableKey" ? Keys : [Keys[0]], api.AiProvider.Requests.Select(request => request.ApiKey));
        await AssertUnchangedAsync(admin, StartModel);

        HttpResponseMessage CreateAnswer() =>
            outcome switch
            {
                "notFound" => AiProviderHttpMessageHandler.CreateError(404, "not_found_error"),
                "accessDenied" => AiProviderHttpMessageHandler.CreateError(403, "permission_error"),
                "badRequest" => AiProviderHttpMessageHandler.CreateError(400, "invalid_request_error"),
                "inputTooLarge" => AiProviderHttpMessageHandler.CreateError(413, "request_too_large"),
                "cutOff" => AiProviderHttpMessageHandler.CreateText(UsableAnswer, "max_tokens"),
                "refusal" => AiProviderHttpMessageHandler.CreateText(UsableAnswer, "refusal"),
                "noText" => AiProviderHttpMessageHandler.CreateText(text: null),
                "noJson" => AiProviderHttpMessageHandler.CreateText("Bananen, Mehl"),
                "noArticle" => AiProviderHttpMessageHandler.CreateText(ItemRefinementSteps.CreateArticles()),
                "nameEmpty" => AiProviderHttpMessageHandler.CreateText(ItemRefinementSteps.CreateArticles((" ", null, null, "fruits"))),
                "refused" => AiProviderHttpMessageHandler.CreateError(401, "authentication_error"),
                "creditBalanceTooLow" => AiProviderHttpMessageHandler.CreateError(400, "invalid_request_error", "Your credit balance is too low."),
                "requestTimeout" => AiProviderHttpMessageHandler.CreateError(408, "timeout_error"),
                "rateLimited" => AiProviderHttpMessageHandler.CreateError(429, "rate_limit_error"),
                "overloaded" => AiProviderHttpMessageHandler.CreateOutage(),
                "connectionLost" => throw new HttpRequestException("The connection failed on purpose."),
                "unreadableBody" => new HttpResponseMessage { Content = new StringContent("No JSON.") },
                "unexpectedException" => throw new InvalidOperationException("The call failed on purpose."),
                _ => throw new ArgumentOutOfRangeException(nameof(outcome), outcome, null),
            };
    }

    [Fact]
    public async Task ChangeModel_WithoutKey_NamesTheMissingKeyWithoutCallingTheProvider()
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Anthropic:ApiKeys"] = "none" });
        var admin = await SignInAdminAsync(api);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        var problem = await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.AiModelNotAccepted);
        Assert.Equal("noUsableKey", problem.GetProperty("reason").GetString());
        Assert.Empty(api.AiProvider.Requests);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task ChangeModel_FirstKeyRefused_IsTestedWithTheNextOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.Answer = (request, _) =>
            Task.FromResult(
                request.ApiKey == Keys[0]
                    ? AiProviderHttpMessageHandler.CreateError(401, "authentication_error")
                    : AiProviderHttpMessageHandler.CreateText(UsableAnswer)
            );

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(Keys, api.AiProvider.Requests.Select(request => request.ApiKey));
    }

    // The host has already read that there is no key and keeps that for a minute
    [Fact]
    public async Task ChangeModel_KeyAddedJustBefore_IsUsedForTheTest()
    {
        const string addedKey = "test-api-key-added-0001";
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Anthropic:ApiKeys"] = "none" });
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AcceptKeys();
        using var addition = await admin.PostKeyAsync("Erster", addedKey, []);
        Assert.Equal(HttpStatusCode.OK, addition.StatusCode);
        api.AiProvider.AnswerWithText(UsableAnswer);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(addedKey, Assert.Single(api.AiProvider.Requests, request => request.Path == "/v1/messages").ApiKey);
    }

    [Fact]
    public async Task ChangeModel_KeyRemovedDuringTheTest_StoresTheModel()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        var test = api.AiProvider.HoldAnswer();
        var change = admin.ChangeModelAsync(NewModel, StartModel);
        await test.WaitForCallAsync();
        using var removal = await admin.RemoveKeyAsync(keyIds[0], keyIds);

        test.Release(AiProviderHttpMessageHandler.CreateText(UsableAnswer));

        using var response = await change;
        Assert.Equal(HttpStatusCode.NoContent, removal.StatusCode);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal([CreateEntry(NewModel)], (await admin.ReadModelsAsync()).Models);
        Assert.Equal([keyIds[1]], await admin.ReadKeyIdsAsync());
    }

    [Fact]
    public async Task ChangeModel_Unchanged_CallsNoProvider()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var response = await admin.ChangeModelAsync($" {StartModel} ", StartModel);

        Assert.Equal(CreateEntry(StartModel), await AdminSettingSteps.ReadAsync<AiModelResponse>(response));
        Assert.Empty(api.AiProvider.Requests);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task ChangeModel_UnknownAction_ReturnsNotFound()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel, UnknownActionKind);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.AiActionNotFound);
        Assert.Empty(api.AiProvider.Requests);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"model":"new-test-model"},"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"anthropic"},"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"openai","model":"new-test-model"},"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"anthropic","model":"  "},"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"anthropic","model":"new\u0000model"},"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"anthropic","model":"Sk-Ant-example"},"expectedModel":{"provider":"anthropic","model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"anthropic","model":"new-test-model"},"expectedModel":{"model":"test-model"}}""")]
    [InlineData("""{"model":{"provider":"anthropic","model":"new-test-model"},"expectedModel":{"provider":"anthropic"}}""")]
    public async Task ChangeModel_FieldMissingOrNotAllowed_IsRefusedWithoutCallingTheProvider(string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var response = await admin.PutModelAsync(body is null ? null : new StringContent(body, Encoding.UTF8, "application/json"));

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Empty(api.AiProvider.Requests);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Theory]
    [InlineData(200, HttpStatusCode.OK)]
    [InlineData(201, HttpStatusCode.BadRequest)]
    public async Task ChangeModel_LongestModel_IsStoredWhileALongerOneIsRefused(int length, HttpStatusCode expectedStatusCode)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);

        using var response = await admin.ChangeModelAsync(new string('m', length), StartModel);

        Assert.Equal(expectedStatusCode, response.StatusCode);
    }

    [Theory]
    [InlineData(StartModel, "anthropic", OtherNewModel)]
    [InlineData(StartModel, "other-provider", StartModel)]
    [InlineData(StartModel, "anthropic", "Test-Model")]
    [InlineData(StartModel, null, null)]
    [InlineData("none", "anthropic", StartModel)]
    public async Task ChangeModel_OtherModelThanExpected_ReturnsConflictWithoutCallingTheProvider(
        string startModel,
        string? expectedProvider,
        string? expectedModel
    )
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Anthropic:Model"] = startModel });
        var admin = await SignInAdminAsync(api);
        var body = JsonSerializer.Serialize(
            new
            {
                model = CreateModel(NewModel),
                expectedModel = expectedProvider is null ? null : new { provider = expectedProvider, model = expectedModel },
            },
            JsonSerializerOptions.Web
        );

        using var response = await admin.PutModelAsync(new StringContent(body, Encoding.UTF8, "application/json"));

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiModelChanged);
        Assert.Empty(api.AiProvider.Requests);
        await AssertUnchangedAsync(admin, startModel == "none" ? null : startModel);
    }

    [Theory]
    [InlineData(StartModel)]
    [InlineData("none")]
    public async Task ChangeModel_ModelChangedDuringTheTest_ReturnsConflict(string startModel)
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Anthropic:Model"] = startModel });
        var admin = await SignInAdminAsync(api);
        var expectedModel = startModel == "none" ? null : startModel;
        var test = api.AiProvider.HoldAnswer();
        var change = admin.ChangeModelAsync(NewModel, expectedModel);
        await test.WaitForCallAsync();
        api.AiProvider.AnswerWithText(UsableAnswer);
        using var otherChange = await admin.ChangeModelAsync(OtherNewModel, expectedModel);

        test.Release(AiProviderHttpMessageHandler.CreateText(UsableAnswer));

        using var response = await change;
        Assert.Equal(HttpStatusCode.OK, otherChange.StatusCode);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiModelChanged);
        var list = await admin.ReadModelsAsync();
        Assert.Equal([CreateEntry(OtherNewModel)], list.Models);
        Assert.Equal(CreateModel(OtherNewModel), Assert.Single(list.Changes).NewModel);
    }

    [Fact]
    public async Task ChangeModel_OnlyProviderChangedDuringTheTest_ReturnsConflict()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var test = api.AiProvider.HoldAnswer();
        var change = admin.ChangeModelAsync(NewModel, StartModel);
        await test.WaitForCallAsync();
        await Administration.ChangeProviderOfAiActionModelAsync(ActionKind, "other-provider");

        test.Release(AiProviderHttpMessageHandler.CreateText(UsableAnswer));

        using var response = await change;
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiModelChanged);
        var list = await admin.ReadModelsAsync();
        Assert.Equal([new AiModelResponse(ActionKind, new AiModelChoiceResponse("other-provider", StartModel))], list.Models);
        Assert.Empty(list.Changes);
    }

    [Fact]
    public async Task ChangeModel_TwoAtTheSameTime_StoresOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockAiActionModelsAsync())
        {
            changes = [admin.ChangeModelAsync(NewModel, StartModel), admin.ChangeModelAsync(OtherNewModel, StartModel)];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        await AssertOneStoredAsync(admin, changes);
    }

    [Fact]
    public async Task ChangeModel_TwoFirstModelsAtTheSameTime_StoresOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString, WithoutStartModel);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.BeginAiActionModelInsertAsync(ActionKind, "anthropic", StartModel))
        {
            changes = [admin.ChangeModelAsync(NewModel, expectedModel: null), admin.ChangeModelAsync(OtherNewModel, expectedModel: null)];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        await AssertOneStoredAsync(admin, changes);
    }

    [Theory]
    [InlineData(StartModel, true)]
    [InlineData(StartModel, false)]
    [InlineData("none", true)]
    [InlineData("none", false)]
    public async Task ChangeModel_AnswerOfTheCommitLost_CountsAsStored(string startModel, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Anthropic:Model"] = startModel, ["Database:MaxRetryDelay"] = "00:00:00.010" },
            interceptor: commits
        );
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        commits.CommitsUntilLoss = 1;

        using var response = await admin.ChangeModelAsync(NewModel, startModel == "none" ? null : startModel);

        Assert.Equal(CreateEntry(NewModel), await AdminSettingSteps.ReadAsync<AiModelResponse>(response));
        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Single(api.AiProvider.Requests);
        var list = await admin.ReadModelsAsync();
        Assert.Equal([CreateEntry(NewModel)], list.Models);
        Assert.Single(list.Changes);
    }

    [Theory]
    [InlineData("ai.action_models")]
    [InlineData("ai.action_model_changes")]
    public async Task ChangeModel_OneOfTheWritesFails_ChangesNothing(string table)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        await Administration.FailWritesAsync(table, "INSERT OR UPDATE", "true", PostgresErrorCodes.RaiseException);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task ChangeModel_ModelLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010", ["Sync:LockTimeout"] = "00:00:00.100" }
        );
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        await using (await Administration.LockAiActionModelsAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            using var response = await admin
                .ChangeModelAsync(NewModel, StartModel)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken);

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task ChangeModel_KeyRingDisturbed_ReturnsServiceUnavailable()
    {
        var dataProtection = new DisturbedDataProtectionProvider();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            configureServices: services => services.AddSingleton<IDataProtectionProvider>(dataProtection)
        );
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        dataProtection.IsDisturbed = true;

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task ChangeModel_ProviderSilentForSixtySeconds_ReturnsProviderUnavailable()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var test = api.AiProvider.HoldAnswer();
        var change = admin.ChangeModelAsync(NewModel, StartModel);
        await test.WaitForCallAsync();

        api.TimeProvider.Advance(TimeSpan.FromSeconds(60));

        using var response = await change.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadGateway, TestProblemTypes.AiProviderUnavailable);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task ChangeModel_RequestAbortedDuringTheTest_StoresNothingAndLogsNoFailedCall()
    {
        var logRecords = new List<LogRecord>();
        await using (var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords))
        {
            var admin = await SignInAdminAsync(api);
            var test = api.AiProvider.HoldAnswer();
            using var abortion = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
            using var request = new HttpRequestMessage(HttpMethod.Put, $"/v1/admin/ai/models/{ActionKind}");
            request.Headers.Authorization = new("Bearer", TestTokens.Create(admin.AuthUserId));
            request.Content = AiModelSteps.CreateChange(NewModel, StartModel);
            var change = api.HttpClient.SendAsync(request, abortion.Token);
            await test.WaitForCallAsync();

            await abortion.CancelAsync();
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => change);
            await test.WaitForCancellationAsync();
        }

        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == "AiCallFailed");
        await using var laterApi = await ApiHost.StartAsync(connectionString);
        await AssertUnchangedAsync(await SignInAdminAsync(laterApi), StartModel);
    }

    [Fact]
    public async Task ChangeModel_AccountDeletedMeanwhile_ReturnsAccountGone()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        await using var deletion = await Administration.BeginUserDeletionAsync(formerAdmin.AccountId);
        var change = formerAdmin.ChangeModelAsync(NewModel, StartModel);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        using var response = await change;
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertUnchangedAsync(admin, StartModel);
    }

    [Fact]
    public async Task GetModels_AccountDeleted_KeepsItsChangesWithoutName()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AnswerWithText(UsableAnswer);
        using var firstChange = await formerAdmin.ChangeModelAsync(NewModel, StartModel);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        using var secondChange = await admin.ChangeModelAsync(OtherNewModel, NewModel);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        Assert.Equal(
            [(OtherNewModel, admin.DisplayName), (NewModel, null)],
            (await admin.ReadModelsAsync()).Changes.Select(change => (change.NewModel.Model, change.ChangedBy))
        );
    }

    [Fact]
    public async Task GetModels_RowOfUnknownAction_IsIgnoredAndStays()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await Administration.AddAiActionModelAsync(UnknownActionKind, "other-provider", OtherNewModel);
        api.AiProvider.AnswerWithText(UsableAnswer);

        using var response = await admin.ChangeModelAsync(NewModel, StartModel);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var list = await admin.ReadModelsAsync();
        Assert.Equal([CreateEntry(NewModel)], list.Models);
        Assert.Equal(NewModel, GetModel(await RefineAfterAsync(api, list.AppliesWithinSeconds)));
        Assert.Equal(
            [(UnknownActionKind, "other-provider", OtherNewModel), (ActionKind, "anthropic", NewModel)],
            (
                await api.QueryDatabaseAsync(context =>
                    context.Set<AiActionModel>().OrderBy(entry => entry.ActionKind).ToListAsync(TestContext.Current.CancellationToken)
                )
            ).Select(entry => (entry.ActionKind, entry.Provider, entry.Model))
        );
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static AiModelChoiceResponse CreateModel(string model) => new("anthropic", model);

    private static AiModelResponse CreateEntry(string model) => new(ActionKind, CreateModel(model));

    private static string? GetModel(AiProviderRequest request)
    {
        using var body = JsonDocument.Parse(request.Body);
        return body.RootElement.GetProperty("model").GetString();
    }

    private static async Task<AiProviderRequest> RefineAfterAsync(ApiHost api, int seconds)
    {
        api.AiProvider.AnswerWithText(UsableAnswer);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(seconds));
        await ItemRefinementSteps.CreateRawItemAsync(api);
        var previousCount = api.AiProvider.Requests.Count;
        await ItemRefinementSteps.RunAsync(api);
        return Assert.Single(api.AiProvider.Requests.Skip(previousCount));
    }

    private static async Task AssertUnchangedAsync(SyncTestDevice admin, string? model)
    {
        var list = await admin.ReadModelsAsync();
        Assert.Equal([new AiModelResponse(ActionKind, model is null ? null : CreateModel(model))], list.Models);
        Assert.Empty(list.Changes);
    }

    private static async Task AssertOneStoredAsync(SyncTestDevice admin, Task<HttpResponseMessage>[] changes)
    {
        using var firstResponse = await changes[0];
        using var secondResponse = await changes[1];
        var (winner, loser) = firstResponse.IsSuccessStatusCode ? (firstResponse, secondResponse) : (secondResponse, firstResponse);
        var stored = await AdminSettingSteps.ReadAsync<AiModelResponse>(winner);
        await SyncTestDevice.AssertProblemAsync(loser, HttpStatusCode.Conflict, TestProblemTypes.AiModelChanged);
        var list = await admin.ReadModelsAsync();
        Assert.Equal([stored], list.Models);
        Assert.Equal(stored.Model, Assert.Single(list.Changes).NewModel);
    }
}
