using System.Net;
using System.Text;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Admin;

public class AiPauseEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangePause_PausedAndStarted_IsRecordedWithTheTrimmedReasons()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        var paused = await admin.ChangeAiPauseAsync(isPaused: true, " made-up reason\n").ReadBodyAsync<AiPauseResponse>();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var started = await admin.ChangeAiPauseAsync(isPaused: false, "another made-up reason").ReadBodyAsync<AiPauseResponse>();

        var first = new AiPauseChangeResponse(IsPaused: true, "made-up reason", Start.ToUnixTimeMilliseconds(), admin.DisplayName);
        Assert.True(paused.IsPaused);
        Assert.Equal([first], paused.Changes);
        Assert.False(started.IsPaused);
        Assert.Equal(
            [
                new AiPauseChangeResponse(
                    IsPaused: false,
                    "another made-up reason",
                    Start.AddMinutes(1).ToUnixTimeMilliseconds(),
                    admin.DisplayName
                ),
                first,
            ],
            started.Changes
        );
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangePause_AlreadyInTheWantedState_ReturnsConflictWithoutASecondEntry(bool isPaused)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        bool[] changes = isPaused ? [true] : [false, true];
        foreach (var change in changes.Reverse())
        {
            await admin.ChangeAiPauseAsync(change).SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        }

        await admin.ChangeAiPauseAsync(isPaused).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AiPauseChanged);
        await otherAdmin.ChangeAiPauseAsync(isPaused).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AiPauseChanged);

        await AssertPauseAsync(admin, isPaused, changes);
    }

    [Fact]
    public async Task ChangePause_SameChangeAtTheSameTime_IsStoredOnce()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockAiPauseAsync())
        {
            changes = [admin.ChangeAiPauseAsync(isPaused: true), otherAdmin.ChangeAiPauseAsync(isPaused: true)];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        var responses = await Task.WhenAll(changes);
        Assert.Single(responses, response => response.StatusCode == HttpStatusCode.OK);
        var refused = Assert.Single(responses, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(refused, HttpStatusCode.Conflict, TestProblemTypes.AiPauseChanged);
        await AssertPauseAsync(admin, isPaused: true, [true]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangePause_AnswerOfTheCommitIsLost_CountsAsStored(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits: commits);
        var admin = await SignInAdminAsync(api);
        commits.CommitsUntilLoss = 1;

        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        await AssertPauseAsync(admin, isPaused: true, [true]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangePause_AccountDeletedMeanwhile_ReturnsAccountGoneWithoutAChange(bool isOnlyMarked)
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        await using var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(formerAdmin.AccountId)
            : await Administration.BeginUserDeletionAsync(formerAdmin.AccountId);
        var change = formerAdmin.ChangeAiPauseAsync(isPaused: true);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        await change.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertPauseAsync(admin, isPaused: false, []);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"reason":"made-up reason"}""")]
    [InlineData("""{"isPaused":null,"reason":"made-up reason"}""")]
    [InlineData("""{"isPaused":true}""")]
    [InlineData("""{"isPaused":true,"reason":" \n "}""")]
    [InlineData("""{"isPaused":true,"reason":"TOO_LONG"}""")]
    public async Task ChangePause_IncompleteBodyOrInvalidReason_IsRefusedWithoutAChange(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin
            .PostAsync(AiPauseSteps.ChangesPath, CreateContent(body?.Replace("TOO_LONG", new string('x', 201), StringComparison.Ordinal)))
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        await AssertPauseAsync(admin, isPaused: false, []);
    }

    [Theory]
    [InlineData("""{"isPaused":false}""")]
    [InlineData("""{"isPaused":false,"reason":" \n "}""")]
    public async Task ChangePause_StartedWithoutReason_StaysPaused(string body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();

        await admin.PostAsync(AiPauseSteps.ChangesPath, CreateContent(body)).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        await AssertPauseAsync(admin, isPaused: true, [true]);
    }

    [Theory]
    [InlineData("ai.pause")]
    [InlineData("ai.pause_changes")]
    public async Task ChangePause_OneOfTheWritesFails_ChangesNothing(string table)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await Administration.FailWritesAsync(table, "INSERT OR UPDATE", "true", PostgresErrorCodes.RaiseException);

        using var response = await admin.ChangeAiPauseAsync(isPaused: true);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertPauseAsync(admin, isPaused: false, []);
    }

    [Fact]
    public async Task ChangePause_PauseLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await StartApiAsync(lockTimeout: "00:00:00.100");
        var admin = await SignInAdminAsync(api);
        await using (await Administration.LockAiPauseAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            await admin
                .ChangeAiPauseAsync(isPaused: true)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken)
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertPauseAsync(admin, isPaused: false, []);
    }

    [Fact]
    public async Task GetPause_ChangesOfADeletedAndARenamedAccount_ReturnsThemNewestFirstWithTheNamesOfNow()
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        await formerAdmin.ChangeAiPauseAsync(isPaused: true, "first").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeAiPauseAsync(isPaused: false, "second").SucceedAsync();
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, AiPauseSteps.PausePath);

        Assert.Equal(
            $$"""{"isPaused":false,"appliesWithinSeconds":5,"changes":[{"isPaused":false,"reason":"second","changedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"changedBy":"Berta"},{"isPaused":true,"reason":"first","changedAt":{{Start.ToUnixTimeMilliseconds()}},"changedBy":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task ChangeKeyAndModel_AiPaused_TestsAndStoresBoth()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();

        api.AiProvider.AcceptKeys();
        await admin.PostKeyAsync("Erster", "test-api-key-added-0001", await admin.ReadKeyIdsAsync()).SucceedAsync();
        api.AiProvider.AnswerWithText(ItemRefinementSteps.CreateArticles(("Hafermilch", 2, "liter", "dairy")));
        await admin.ChangeModelAsync("other-model", ApiHost.AiProviderModel).SucceedAsync();

        Assert.Equal(["/v1/models", "/v1/messages"], api.AiProvider.Requests.Select(request => request.Path));
    }

    private Task<ApiHost> StartApiAsync(LostCommitAnswer? commits = null, string? lockTimeout = null)
    {
        var configuration = new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" };
        if (lockTimeout is not null)
        {
            configuration["Sync:LockTimeout"] = lockTimeout;
        }

        return ApiHost.StartAsync(connectionString, configuration, interceptor: commits);
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static StringContent? CreateContent(string? body) => body is null ? null : new StringContent(body, Encoding.UTF8, "application/json");

    private static async Task AssertPauseAsync(SyncTestDevice admin, bool isPaused, bool[] changes)
    {
        var pause = await admin.ReadAiPauseAsync();
        Assert.Equal(isPaused, pause.IsPaused);
        Assert.Equal(changes, pause.Changes.Select(change => change.IsPaused));
    }
}
