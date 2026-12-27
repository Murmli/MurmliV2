using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Ai;

public class AiSettingsSeederTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task Start_EmptyDatabase_StoresTheStartValuesInOrder()
    {
        await using var api = await StartAsync(" first-key ,second-key");

        Assert.Equal([("Startwert 1", "-key", 1), ("Startwert 2", "-key", 2)], await ReadKeysAsync(api));
        Assert.Equal([("anthropic", 1)], await ReadListsAsync(api));
        Assert.Empty(await api.QueryDatabaseAsync(context => context.Set<AiProviderKeyChange>().ToListAsync(TestContext.Current.CancellationToken)));
        Assert.Equal(["first-key", "second-key"], await AskWithEveryKeyAsync(api));
    }

    [Fact]
    public async Task Start_ShortStartValues_ShowsNoneWhole()
    {
        await using var api = await StartAsync("abcde,abcd,ab,a");

        Assert.Equal(["bcde", "bcd", "b", ""], (await ReadKeysAsync(api)).Select(key => key.LastCharacters));
    }

    [Fact]
    public async Task Start_KeysStored_KeepsThemInsteadOfTheStartValues()
    {
        await using (await StartAsync("first-key")) { }

        await using var api = await StartAsync("second-key,third-key");

        Assert.Equal(["first-key"], await AskWithEveryKeyAsync(api));
    }

    [Fact]
    public async Task Start_AllKeysRemoved_AddsNothing()
    {
        await using (var firstApi = await StartAsync("first-key"))
        {
            var admin = await AdminSettingSteps.SignInAdminAsync(firstApi, connectionString);
            var keyIds = await admin.ReadKeyIdsAsync();
            using var removal = await admin.RemoveKeyAsync(Assert.Single(keyIds), keyIds);
            Assert.True(removal.IsSuccessStatusCode);
        }

        await using var api = await StartAsync("first-key");

        Assert.Empty(await ReadKeysAsync(api));
    }

    [Fact]
    public async Task Start_TwoHostsAtOnce_StoreOneSet()
    {
        await using (await StartAsync(apiKeys: null)) { }
        var firstRead = new InterruptedRead("ai.provider_key_lists") { StatementsUntilInterruption = 1 };
        var secondRead = new InterruptedRead("ai.provider_key_lists") { StatementsUntilInterruption = 1 };
        LetMeet(firstRead, secondRead);

        var hosts = await Task.WhenAll(
            StartAsync("first-key,second-key", interceptors: firstRead),
            StartAsync("first-key,second-key", interceptors: secondRead)
        );

        await using var firstApi = hosts[0];
        await using var secondApi = hosts[1];
        Assert.Equal([("Startwert 1", "-key", 1), ("Startwert 2", "-key", 2)], await ReadKeysAsync(firstApi));
        Assert.Equal(["first-key", "second-key"], await AskWithEveryKeyAsync(firstApi));
        Assert.Equal(["first-key", "second-key"], await AskWithEveryKeyAsync(secondApi));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Start_AnswerOfTheCommitLost_StoresTheStartValuesOnce(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        // The migration commits before, so only the read of the list tells that the next commit stores the keys
        var read = new InterruptedRead("ai.provider_key_lists")
        {
            StatementsUntilInterruption = 1,
            Interruption = () =>
            {
                commits.CommitsUntilLoss = 1;
                return Task.CompletedTask;
            },
        };

        await using var api = await StartAsync("first-key,second-key", interceptors: [read, commits]);

        Assert.Equal(0, read.StatementsUntilInterruption);

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal([("Startwert 1", "-key", 1), ("Startwert 2", "-key", 2)], await ReadKeysAsync(api));
        Assert.Equal([("anthropic", 1)], await ReadListsAsync(api));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("none")]
    public async Task Start_WithoutStartValue_LeavesTheDatabaseEmpty(string? apiKeys)
    {
        await using var api = await StartAsync(apiKeys);

        Assert.Empty(await ReadKeysAsync(api));
        Assert.Empty(await ReadListsAsync(api));
    }

    [Fact]
    public async Task Start_KeyUnreadable_LogsItsPosition()
    {
        var logRecords = new List<LogRecord>();
        await using (await StartAsync("first-key,second-key")) { }
        await new DatabaseAdministration(connectionString).MakeAiKeyUnreadableAsync(position: 2);

        await using (await ApiHost.StartAsync(connectionString, logRecords: logRecords)) { }

        var warning = Assert.Single(logRecords, record => record.EventId.Name == "AiKeyUnreadable");
        Assert.Contains(new KeyValuePair<string, object?>("KeyNumber", 2), warning.Attributes!);
    }

    [Fact]
    public async Task Start_ModelMissing_StoresTheStartValue()
    {
        await using (await StartWithModelAsync("none")) { }

        await using var api = await StartWithModelAsync(" first-model ");

        Assert.Equal([(AiModelSteps.ActionKind, "anthropic", "first-model")], await ReadModelsAsync(api));
        Assert.Empty(await api.QueryDatabaseAsync(context => context.Set<AiActionModelChange>().ToListAsync(TestContext.Current.CancellationToken)));
        await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Contains("\"first-model\"", Assert.Single(api.AiProvider.Requests).Body, StringComparison.Ordinal);
    }

    [Fact]
    public async Task Start_ModelStored_KeepsIt()
    {
        await using (await StartWithModelAsync("first-model")) { }

        await using var api = await StartWithModelAsync("second-model");

        Assert.Equal([(AiModelSteps.ActionKind, "anthropic", "first-model")], await ReadModelsAsync(api));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("none")]
    public async Task Start_WithoutStartValues_StartsWithoutModel(string? model)
    {
        await using var api = await StartWithModelAsync(model);

        Assert.Empty(await ReadModelsAsync(api));
    }

    [Fact]
    public async Task Start_TwoHostsAtOnce_StoreOneModel()
    {
        await using (await StartWithModelAsync("none")) { }
        var firstRead = new InterruptedRead("ai.action_models") { StatementsUntilInterruption = 1 };
        var secondRead = new InterruptedRead("ai.action_models") { StatementsUntilInterruption = 1 };
        LetMeet(firstRead, secondRead);

        var hosts = await Task.WhenAll(StartWithModelAsync("first-model", firstRead), StartWithModelAsync("first-model", secondRead));

        await using var firstApi = hosts[0];
        await using var secondApi = hosts[1];
        Assert.Equal([(AiModelSteps.ActionKind, "anthropic", "first-model")], await ReadModelsAsync(firstApi));
    }

    [Fact]
    public async Task Start_AnswerToTheModelInsertLost_StoresTheStartValueOnce()
    {
        var insert = new InterruptedInsert("ai.action_models") { LosesNextAnswer = true };

        await using var api = await StartWithModelAsync("first-model", insert);

        Assert.False(insert.LosesNextAnswer);
        Assert.Equal([(AiModelSteps.ActionKind, "anthropic", "first-model")], await ReadModelsAsync(api));
    }

    private Task<ApiHost> StartAsync(string? apiKeys, params IInterceptor[] interceptors) =>
        StartAsync("Anthropic:ApiKeys", apiKeys, interceptors);

    private Task<ApiHost> StartWithModelAsync(string? model, params IInterceptor[] interceptors) =>
        StartAsync("Anthropic:Model", model, interceptors);

    private Task<ApiHost> StartAsync(string setting, string? startValue, IInterceptor[] interceptors) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { [setting] = startValue, ["Database:MaxRetryDelay"] = "00:00:00.010" },
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(interceptors))
        );

    // Neither host writes before both have read
    private static void LetMeet(InterruptedRead firstRead, InterruptedRead secondRead)
    {
        var firstHasRead = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var secondHasRead = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        firstRead.Interruption = () => MeetAsync(firstHasRead, secondHasRead);
        secondRead.Interruption = () => MeetAsync(secondHasRead, firstHasRead);

        static Task MeetAsync(TaskCompletionSource own, TaskCompletionSource other)
        {
            own.SetResult();
            return other.Task.WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken);
        }
    }

    // Refuses every key, so the provider gets all of them in their order
    private static async Task<IEnumerable<string>> AskWithEveryKeyAsync(ApiHost api)
    {
        api.AiProvider.Answer = (_, _) => Task.FromResult(AiProviderHttpMessageHandler.CreateError(401, "authentication_error"));
        await ItemRefinementSteps.CreateRawItemAsync(api);
        await ItemRefinementSteps.RunAsync(api);
        return api.AiProvider.Requests.Select(request => request.ApiKey);
    }

    private static async Task<IEnumerable<(string Name, string LastCharacters, int Position)>> ReadKeysAsync(ApiHost api) =>
        (
            await api.QueryDatabaseAsync(context =>
                context.Set<AiProviderKey>().AsNoTracking().OrderBy(key => key.Position).ToListAsync(TestContext.Current.CancellationToken)
            )
        ).Select(key => (key.Name, key.LastCharacters, key.Position));

    private static async Task<IEnumerable<(string ActionKind, string Provider, string Model)>> ReadModelsAsync(ApiHost api) =>
        (
            await api.QueryDatabaseAsync(context =>
                context.Set<AiActionModel>().AsNoTracking().ToListAsync(TestContext.Current.CancellationToken)
            )
        ).Select(entry => (entry.ActionKind, entry.Provider, entry.Model));

    private static async Task<IEnumerable<(string Provider, int Version)>> ReadListsAsync(ApiHost api) =>
        (
            await api.QueryDatabaseAsync(context =>
                context.Set<AiProviderKeyList>().AsNoTracking().ToListAsync(TestContext.Current.CancellationToken)
            )
        ).Select(list => (list.Provider, list.Version));
}
