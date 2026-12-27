using System.Globalization;
using System.Net;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Ai;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Admin;

public class AiModelPriceEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string Model = "test-model";

    private const string OtherModel = "other-test-model";

    private static readonly AiModelPriceState FirstState = new(new DateOnly(2026, 2, 10), 1111.5m, 2222.000001m);

    private static readonly AiModelPriceState SecondState = new(new DateOnly(2026, 3, 20), 3333, 4444.25m);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Theory]
    [InlineData("POST")]
    [InlineData("PUT")]
    [InlineData("DELETE")]
    public async Task WritePrice_ValidState_StoresItAndRecordsAccountTimeAndBothStates(string method)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        using var response = await WriteAsync(admin, method, price);

        if (method == "DELETE")
        {
            Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        }
        else
        {
            var written = await AdminSettingSteps.ReadAsync<AiModelPriceResponse>(response);
            Assert.Equal((Model, SecondState), (written.Model, written.State));
            Assert.Equal(method == "PUT", written.Id == price.Id);
        }

        var now = api.TimeProvider.GetUtcNow();
        var list = await admin.ReadPricesAsync();
        Assert.Equal(GetStatesAfter(method), list.Prices.Select(stored => stored.State));
        Assert.Equal(GetRecordOf(method, now, admin), list.Changes[0]);
        Assert.Equal(2, list.Changes.Count);
        Assert.Equal(
            [admin.AccountId, admin.AccountId],
            await api.QueryDatabaseAsync(context =>
                context.Set<AiModelPriceChange>().Select(change => change.AccountId).ToListAsync(TestContext.Current.CancellationToken)
            )
        );
    }

    [Theory]
    [InlineData("0", "0")]
    [InlineData("999999.999999", "0.000001")]
    public async Task AddPrice_OutermostAmounts_StoresThemExactly(string input, string output)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var model = new string('m', 200);

        using var response = await admin.SendPriceAsync(HttpMethod.Post, priceId: null, CreateAddition($"  {model} ", input, output));

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var stored = Assert.Single((await admin.ReadPricesAsync()).Prices);
        Assert.Equal(
            (model, ParseAmount(input), ParseAmount(output)),
            (stored.Model, stored.State.InputPerMillionTokens, stored.State.OutputPerMillionTokens)
        );
    }

    [Theory]
    [InlineData("-0.000001", "1")]
    [InlineData("1", "-918273645")]
    [InlineData("1000000", "1")]
    [InlineData("1", "999999.9999991")]
    [InlineData("0.0000001", "1")]
    [InlineData("1", "1e-30")]
    [InlineData("null", "1")]
    [InlineData("1", "null")]
    public async Task AddPrice_AmountMissingOrNotAllowed_RejectsWithoutPriceOrRecord(string input, string output) =>
        await AssertInvalidAsync(HttpMethod.Post, CreateAddition(Model, input, output));

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("a\\u0000b")]
    [InlineData(null)]
    public async Task AddPrice_ModelBlankUnstorableOrTooLong_RejectsWithoutPriceOrRecord(string? model) =>
        await AssertInvalidAsync(HttpMethod.Post, CreateAddition(model ?? new string('m', 201), "1", "1"));

    [Theory]
    [InlineData("POST", null)]
    [InlineData("POST", "{}")]
    [InlineData("POST", """{"model":"test-model"}""")]
    [InlineData("POST", """{"state":{"validFrom":"2026-02-10","inputPerMillionTokens":1,"outputPerMillionTokens":1}}""")]
    [InlineData("POST", """{"model":"test-model","state":{"inputPerMillionTokens":1,"outputPerMillionTokens":1}}""")]
    [InlineData("PUT", null)]
    [InlineData("PUT", """{"state":{"validFrom":"2026-02-10","inputPerMillionTokens":1,"outputPerMillionTokens":1}}""")]
    [InlineData("PUT", """{"expectedState":{"validFrom":"2026-02-10","inputPerMillionTokens":1,"outputPerMillionTokens":1}}""")]
    [InlineData(
        "PUT",
        """{"state":{"validFrom":"2026-02-10","inputPerMillionTokens":1},"expectedState":{"validFrom":"2026-02-10","inputPerMillionTokens":1,"outputPerMillionTokens":1}}"""
    )]
    [InlineData(
        "PUT",
        """{"state":{"validFrom":"2026-02-10","inputPerMillionTokens":-1,"outputPerMillionTokens":1},"expectedState":{"validFrom":"2026-02-10","inputPerMillionTokens":1,"outputPerMillionTokens":1}}"""
    )]
    [InlineData("DELETE", null)]
    [InlineData("DELETE", "{}")]
    [InlineData("DELETE", """{"expectedState":{"validFrom":"2026-02-10","outputPerMillionTokens":1}}""")]
    public async Task WritePrice_IncompleteBody_RejectsWithoutPriceOrRecord(string method, string? body) =>
        await AssertInvalidAsync(new HttpMethod(method), body is null ? null : CreateContent(body));

    [Fact]
    public async Task AddPrice_SameModelAndDay_RejectsSecondButNotOtherModelOrDay()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await admin.AddPriceAsync(Model, FirstState);

        using var duplicate = await admin.PostPriceAsync(Model, SecondState with { ValidFrom = FirstState.ValidFrom });

        await AssertProblemWithoutValuesAsync(duplicate, HttpStatusCode.Conflict, TestProblemTypes.AiModelPriceExists);
        await admin.AddPriceAsync(OtherModel, FirstState);
        await admin.AddPriceAsync(Model, SecondState);
        var list = await admin.ReadPricesAsync();
        Assert.Equal(
            [(OtherModel, FirstState), (Model, SecondState), (Model, FirstState)],
            list.Prices.Select(price => (price.Model, price.State))
        );
        Assert.Equal(3, list.Changes.Count);
    }

    [Fact]
    public async Task ChangePrice_OntoDayOfAnotherPrice_RejectsWithoutChangeOrRecord()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        await admin.AddPriceAsync(Model, SecondState);

        using var response = await admin.PutPriceAsync(price.Id, FirstState with { ValidFrom = SecondState.ValidFrom }, FirstState);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiModelPriceExists);
        await AssertStatesAsync(admin, [SecondState, FirstState], expectedChangeCount: 2);
    }

    [Fact]
    public async Task ChangePrice_StateAlreadyStored_SucceedsWithoutRecord()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);

        using var response = await admin.PutPriceAsync(price.Id, FirstState, FirstState);

        Assert.Equal(price, await AdminSettingSteps.ReadAsync<AiModelPriceResponse>(response));
        await AssertStatesAsync(admin, [FirstState], expectedChangeCount: 1);
    }

    [Theory]
    [InlineData("PUT", "2026-02-11", "1111.5", "2222.000001")]
    [InlineData("PUT", "2026-02-10", "1111.6", "2222.000001")]
    [InlineData("PUT", "2026-02-10", "1111.5", "2222")]
    [InlineData("DELETE", "2026-02-11", "1111.5", "2222.000001")]
    [InlineData("DELETE", "2026-02-10", "1111.6", "2222.000001")]
    [InlineData("DELETE", "2026-02-10", "1111.5", "2222")]
    public async Task WritePrice_SomeoneElseChangedItSinceTheRead_RejectsAndKeepsTheirState(
        string method,
        string seenValidFrom,
        string seenInput,
        string seenOutput
    )
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var firstAdmin = await SignInAdminAsync(api);
        var secondAdmin = await SignInAdminAsync(api);
        var seenState = ParseState(seenValidFrom, seenInput, seenOutput);
        var seenPrice = await firstAdmin.AddPriceAsync(Model, seenState);
        using var firstResponse = await firstAdmin.PutPriceAsync(seenPrice.Id, FirstState, seenState);
        Assert.Equal(HttpStatusCode.OK, firstResponse.StatusCode);

        using var secondResponse = await WriteAsync(secondAdmin, method, seenPrice);

        await AssertProblemWithoutValuesAsync(secondResponse, HttpStatusCode.Conflict, TestProblemTypes.AiModelPriceChanged);
        await AssertStatesAsync(secondAdmin, [FirstState], expectedChangeCount: 2);
    }

    [Theory]
    [InlineData("PUT")]
    [InlineData("DELETE")]
    public async Task WritePrice_PriceDeleted_ReturnsNotFoundWithoutRecord(string method)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        using var deletion = await admin.DeletePriceAsync(price.Id, FirstState);
        Assert.Equal(HttpStatusCode.NoContent, deletion.StatusCode);

        using var response = await WriteAsync(admin, method, price);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.NotFound, TestProblemTypes.AiModelPriceNotFound);
        await AssertStatesAsync(admin, [], expectedChangeCount: 2);
    }

    [Theory]
    [InlineData("PUT", "PUT")]
    [InlineData("PUT", "DELETE")]
    [InlineData("DELETE", "DELETE")]
    public async Task WritePrice_TwoConcurrentWritesOfAPrice_StoresAndRecordsOnlyOne(string firstMethod, string secondMethod)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        Task<HttpResponseMessage>[] writes;
        // Both have read the price, wait for this lock and continue at once when it goes
        await using (await Administration.LockAiModelPriceRowAsync(price.Id))
        {
            writes = [WriteAsync(admin, firstMethod, price), WriteAsync(admin, secondMethod, price)];
            await Administration.WaitForLockWaitersAsync(writes.Length);
        }

        using var firstResponse = await writes[0];
        using var secondResponse = await writes[1];

        var (winner, loser) = firstResponse.IsSuccessStatusCode ? (firstMethod, secondResponse) : (secondMethod, firstResponse);
        await AssertProblemWithoutValuesAsync(loser, HttpStatusCode.Conflict, TestProblemTypes.AiModelPriceChanged);
        var list = await admin.ReadPricesAsync();
        Assert.Equal(GetStatesAfter(winner), list.Prices.Select(stored => stored.State));
        Assert.Equal(2, list.Changes.Count);
        Assert.Contains(GetRecordOf(winner, api.TimeProvider.GetUtcNow(), admin), list.Changes);
    }

    [Theory]
    [InlineData("2026-02-11", "1111.5", "2222.000001")]
    [InlineData("2026-02-10", "1111.6", "2222.000001")]
    [InlineData("2026-02-10", "1111.5", "2222")]
    public async Task ChangePrice_ConcurrentChangeOfASingleValueComesFirst_RejectsAndKeepsThatChange(
        string validFrom,
        string input,
        string output
    )
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        var firstChange = ParseState(validFrom, input, output);
        Task<HttpResponseMessage> firstWrite;
        Task<HttpResponseMessage> secondWrite;
        // Both have read the price and get its row in the order in which they started to wait
        await using (await Administration.LockAiModelPriceRowAsync(price.Id))
        {
            firstWrite = admin.PutPriceAsync(price.Id, firstChange, FirstState);
            await Administration.WaitForLockWaitersAsync(1);
            secondWrite = admin.PutPriceAsync(price.Id, SecondState, FirstState);
            await Administration.WaitForLockWaitersAsync(2);
        }

        using var firstResponse = await firstWrite;
        using var secondResponse = await secondWrite;

        Assert.Equal(HttpStatusCode.OK, firstResponse.StatusCode);
        await AssertProblemWithoutValuesAsync(secondResponse, HttpStatusCode.Conflict, TestProblemTypes.AiModelPriceChanged);
        await AssertStatesAsync(admin, [firstChange], expectedChangeCount: 2);
    }

    [Fact]
    public async Task AddPrice_TwoConcurrentAdditionsForADay_StoresAndRecordsOnlyOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        Task<HttpResponseMessage>[] additions;
        await using (await Administration.BeginAiModelPriceInsertAsync(Model, FirstState.ValidFrom))
        {
            additions =
            [
                admin.PostPriceAsync(Model, FirstState),
                admin.PostPriceAsync(Model, SecondState with { ValidFrom = FirstState.ValidFrom }),
            ];
            await Administration.WaitForLockWaitersAsync(additions.Length);
        }

        using var firstResponse = await additions[0];
        using var secondResponse = await additions[1];

        var (winner, loser) = firstResponse.IsSuccessStatusCode ? (firstResponse, secondResponse) : (secondResponse, firstResponse);
        await AssertProblemWithoutValuesAsync(loser, HttpStatusCode.Conflict, TestProblemTypes.AiModelPriceExists);
        var price = await AdminSettingSteps.ReadAsync<AiModelPriceResponse>(winner);
        var list = await admin.ReadPricesAsync();
        Assert.Equal([price], list.Prices);
        Assert.Equal(price.State, Assert.Single(list.Changes).NewState);
    }

    [Theory]
    [InlineData("POST", true)]
    [InlineData("POST", false)]
    [InlineData("PUT", true)]
    [InlineData("PUT", false)]
    [InlineData("DELETE", true)]
    [InlineData("DELETE", false)]
    public async Task WritePrice_AnswerOfTheCommitIsLost_StoresAndRecordsOnce(string method, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            interceptor: commits
        );
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        commits.CommitsUntilLoss = 1;

        using var response = await WriteAsync(admin, method, price);

        Assert.True(response.IsSuccessStatusCode);
        Assert.Equal(0, commits.CommitsUntilLoss);
        var list = await admin.ReadPricesAsync();
        Assert.Equal(GetStatesAfter(method), list.Prices.Select(stored => stored.State));
        Assert.Equal(2, list.Changes.Count);
        Assert.Contains(GetRecordOf(method, api.TimeProvider.GetUtcNow(), admin), list.Changes);
    }

    [Theory]
    [InlineData("POST", "ai.model_prices")]
    [InlineData("POST", "ai.model_price_changes")]
    [InlineData("PUT", "ai.model_prices")]
    [InlineData("PUT", "ai.model_price_changes")]
    [InlineData("DELETE", "ai.model_prices")]
    [InlineData("DELETE", "ai.model_price_changes")]
    public async Task WritePrice_OneOfTheWritesFails_LeavesNeitherPriceNorRecord(string method, string failingTable)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        await Administration.FailWritesAsync(failingTable, "INSERT OR UPDATE OR DELETE", "true", PostgresErrorCodes.RaiseException);

        using var response = await WriteAsync(admin, method, price);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertStatesAsync(admin, [FirstState], expectedChangeCount: 1);
        await Administration.StopFailingWritesAsync();
        using var repetition = await WriteAsync(admin, method, price);
        Assert.True(repetition.IsSuccessStatusCode);
    }

    [Fact]
    public async Task ChangePrice_PriceLocked_ReturnsServiceUnavailableInTimeWithoutChangeOrRecord()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:00.100", ["Database:MaxRetryDelay"] = "00:00:00.010" }
        );
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);
        await using (await Administration.LockAiModelPriceRowAsync(price.Id))
        {
            // Less than a single attempt with the default command timeout of 30 s
            using var response = await admin
                .PutPriceAsync(price.Id, SecondState, FirstState)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken);

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertStatesAsync(admin, [FirstState], expectedChangeCount: 1);
    }

    [Fact]
    public async Task AddPrice_AccountDeletedMeanwhile_ReturnsAccountGoneWithoutPriceOrRecord()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        await using var deletion = await Administration.BeginUserDeletionAsync(formerAdmin.AccountId);
        var addition = formerAdmin.PostPriceAsync(Model, FirstState);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        using var response = await addition;
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertStatesAsync(admin, [], expectedChangeCount: 0);
    }

    [Fact]
    public async Task GetPrices_AccountDeleted_KeepsRecordWithoutAccount()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        await formerAdmin.AddPriceAsync(Model, FirstState);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        var list = await admin.ReadPricesAsync();
        Assert.Equal(FirstState, Assert.Single(list.Prices).State);
        Assert.Equal(
            new AiModelPriceChangeResponse(
                Model,
                OldState: null,
                FirstState,
                api.TimeProvider.GetUtcNow().ToUnixTimeMilliseconds(),
                ChangedBy: null
            ),
            Assert.Single(list.Changes)
        );
    }

    [Fact]
    public async Task GetPrices_SeveralChanges_ListsNewestFirstWithCurrentDisplayNameAndWithoutAccountId()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await admin.AddPriceAsync(Model, FirstState);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.AddPriceAsync(OtherModel, SecondState);
        using var rename = await admin.SetDisplayNameAsync("Anna");
        Assert.Equal(HttpStatusCode.OK, rename.StatusCode);

        using var response = await admin.SendPriceAsync(HttpMethod.Get, priceId: null, content: null);

        var changedAt = api.TimeProvider.GetUtcNow().ToUnixTimeMilliseconds();
        Assert.Equal(
            [
                new AiModelPriceChangeResponse(OtherModel, OldState: null, SecondState, changedAt, "Anna"),
                new AiModelPriceChangeResponse(Model, OldState: null, FirstState, changedAt - 60_000, "Anna"),
            ],
            (await AdminSettingSteps.ReadAsync<AiModelPriceListResponse>(response)).Changes
        );
        Assert.DoesNotContain(
            admin.AccountId.ToString(),
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken),
            StringComparison.OrdinalIgnoreCase
        );
    }

    [Fact]
    public async Task GetPrices_AnswersOfSeveralModels_ListsEachAnsweredModelOnceEvenWithoutPrice()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        foreach (var model in new[] { "test-model-b", "test-model-a", "test-model-b" })
        {
            await Administration.AddAiUsageAsync(
                api.TimeProvider.GetUtcNow(),
                model,
                "refineShoppingListItem",
                inputTokens: 1,
                outputTokens: 1
            );
        }

        await admin.AddPriceAsync(OtherModel, FirstState);

        var list = await admin.ReadPricesAsync();
        Assert.Equal(["test-model-a", "test-model-b"], list.AnsweredModels);
    }

    [Fact]
    public async Task GetPrices_SeveralActionsWithModel_ListsEachConfiguredModelOnceInOrder()
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Anthropic:Model"] = "test-model-b" });
        var admin = await SignInAdminAsync(api);
        await Administration.AddAiActionModelAsync("firstActionOfANewerVersion", "anthropic", "test-model-a");
        await Administration.AddAiActionModelAsync("secondActionOfANewerVersion", "anthropic", "test-model-b");
        await Administration.AddAiActionModelAsync("thirdActionOfANewerVersion", "anthropic", "Test-model-c");

        Assert.Equal(["Test-model-c", "test-model-a", "test-model-b"], (await admin.ReadPricesAsync()).ConfiguredModels);
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static Task<HttpResponseMessage> WriteAsync(SyncTestDevice admin, string method, AiModelPriceResponse price) =>
        method switch
        {
            "POST" => admin.PostPriceAsync(Model, SecondState),
            "PUT" => admin.PutPriceAsync(price.Id, SecondState, price.State),
            "DELETE" => admin.DeletePriceAsync(price.Id, price.State),
            _ => throw new ArgumentOutOfRangeException(nameof(method)),
        };

    private static AiModelPriceState[] GetStatesAfter(string method) =>
        method switch
        {
            "POST" => [SecondState, FirstState],
            "PUT" => [SecondState],
            "DELETE" => [],
            _ => throw new ArgumentOutOfRangeException(nameof(method)),
        };

    private static AiModelPriceChangeResponse GetRecordOf(string method, DateTimeOffset changedAt, SyncTestDevice admin) =>
        new(
            Model,
            method == "POST" ? null : FirstState,
            method == "DELETE" ? null : SecondState,
            changedAt.ToUnixTimeMilliseconds(),
            admin.DisplayName
        );

    private static async Task AssertStatesAsync(SyncTestDevice admin, AiModelPriceState[] expected, int expectedChangeCount)
    {
        var list = await admin.ReadPricesAsync();
        Assert.Equal(expected, list.Prices.Select(price => price.State));
        Assert.Equal(expectedChangeCount, list.Changes.Count);
    }

    private async Task AssertInvalidAsync(HttpMethod method, HttpContent? content)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var price = await admin.AddPriceAsync(Model, FirstState);

        using var response = await admin.SendPriceAsync(method, method == HttpMethod.Post ? null : price.Id, content);

        await AssertProblemWithoutValuesAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await AssertStatesAsync(admin, [FirstState], expectedChangeCount: 1);
    }

    // Nothing beyond these members, so neither the sent state nor the current one
    private static async Task AssertProblemWithoutValuesAsync(HttpResponseMessage response, HttpStatusCode statusCode, string problemType)
    {
        var problem = await SyncTestDevice.AssertProblemAsync(response, statusCode, problemType);
        Assert.Equal(
            ["status", "title", "traceId", "type"],
            problem.EnumerateObject().Select(member => member.Name).Order(StringComparer.Ordinal)
        );
    }

    private static AiModelPriceState ParseState(string validFrom, string input, string output) =>
        new(DateOnly.ParseExact(validFrom, "O", CultureInfo.InvariantCulture), ParseAmount(input), ParseAmount(output));

    private static decimal ParseAmount(string amount) => decimal.Parse(amount, CultureInfo.InvariantCulture);

    private static StringContent CreateAddition(string model, string input, string output) =>
        CreateContent(
            $$$"""{"model":"{{{model}}}","state":{"validFrom":"2026-03-20","inputPerMillionTokens":{{{input}}},"outputPerMillionTokens":{{{output}}}}}"""
        );

    private static StringContent CreateContent(string body) => new(body, Encoding.UTF8, "application/json");
}
