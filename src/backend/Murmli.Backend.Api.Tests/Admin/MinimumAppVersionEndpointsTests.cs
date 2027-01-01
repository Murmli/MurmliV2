using System.Net;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Admin;

public class MinimumAppVersionEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangeMinimumVersion_SetRaisedAndRemoved_IsRecordedForThePlatformWithTheTrimmedReason()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.ChangeMinimumVersionAsync("1.4.0", null, reason: " made-up reason\n").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeMinimumVersionAsync("1.10.0", "1.4.0").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var list = await admin.ChangeMinimumVersionAsync(null, "1.10.0").ReadBodyAsync<MinimumAppVersionListResponse>();

        Assert.Equal(["android", "ios"], list.Platforms.Select(minimum => minimum.Platform));
        Assert.All(list.Platforms, minimum => Assert.Null(minimum.MinimumVersion));
        Assert.Empty(list.Platforms[0].Changes);
        Assert.Equal(
            [
                new MinimumAppVersionChangeResponse("1.10.0", null, "made-up reason", Start.AddMinutes(2).ToUnixTimeMilliseconds(), admin.DisplayName),
                new MinimumAppVersionChangeResponse("1.4.0", "1.10.0", "made-up reason", Start.AddMinutes(1).ToUnixTimeMilliseconds(), admin.DisplayName),
                new MinimumAppVersionChangeResponse(null, "1.4.0", "made-up reason", Start.ToUnixTimeMilliseconds(), admin.DisplayName),
            ],
            list.Platforms[1].Changes
        );
    }

    [Theory]
    [InlineData("1.5.0", "1.4.0")]
    [InlineData("1.5.0", null)]
    [InlineData(null, "1.4.0")]
    public async Task ChangeMinimumVersion_ExpectedVersionOutdated_ReturnsConflictWithoutAChange(string? minimumVersion, string? expectedMinimumVersion)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeMinimumVersionAsync("1.5.0", null).SucceedAsync();

        await admin
            .ChangeMinimumVersionAsync(minimumVersion, expectedMinimumVersion)
            .FailAsync(HttpStatusCode.Conflict, TestProblemTypes.MinimumAppVersionChanged);

        await AssertMinimumAsync(admin, "1.5.0", changeCount: 1);
    }

    [Theory]
    [InlineData(null, "1.5.0")]
    [InlineData("1.4.0", "1.5.0")]
    [InlineData("1.4.0", null)]
    public async Task ChangeMinimumVersion_SameChangeAtTheSameTime_IsStoredOnce(string? before, string? after)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        if (before is not null)
        {
            await admin.ChangeMinimumVersionAsync(before, null).SucceedAsync();
        }

        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockMinimumAppVersionsAsync())
        {
            changes = [admin.ChangeMinimumVersionAsync(after, before), otherAdmin.ChangeMinimumVersionAsync(after, before)];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        var responses = await Task.WhenAll(changes);
        Assert.Single(responses, response => response.StatusCode == HttpStatusCode.OK);
        var refused = Assert.Single(responses, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(refused, HttpStatusCode.Conflict, TestProblemTypes.MinimumAppVersionChanged);
        await AssertMinimumAsync(admin, after, changeCount: before is null ? 1 : 2);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeMinimumVersion_AnswerOfTheCommitIsLost_CountsAsStored(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits: commits);
        var admin = await SignInAdminAsync(api);
        commits.CommitsUntilLoss = 1;

        await admin.ChangeMinimumVersionAsync("1.4.0", null).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        await AssertMinimumAsync(admin, "1.4.0", changeCount: 1);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeMinimumVersion_AccountDeletedMeanwhile_ReturnsAccountGoneWithoutAChange(bool isOnlyMarked)
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        await using var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(formerAdmin.AccountId)
            : await Administration.BeginUserDeletionAsync(formerAdmin.AccountId);
        var change = formerAdmin.ChangeMinimumVersionAsync("1.4.0", null);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        await change.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertMinimumAsync(admin, null, changeCount: 0);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("null")]
    [InlineData("""{"minimumVersion":"1.5.0","expectedMinimumVersion":"1.4.0"}""")]
    [InlineData("""{"minimumVersion":"1.5.0","expectedMinimumVersion":"1.4.0","reason":" \n "}""")]
    [InlineData("""{"minimumVersion":"1.5.0","expectedMinimumVersion":"1.4.0","reason":"TOO_LONG"}""")]
    [InlineData("""{"minimumVersion":"1.5","expectedMinimumVersion":"1.4.0","reason":"made-up reason"}""")]
    [InlineData("""{"minimumVersion":"01.5.0","expectedMinimumVersion":"1.4.0","reason":"made-up reason"}""")]
    [InlineData("""{"minimumVersion":"","expectedMinimumVersion":"1.4.0","reason":"made-up reason"}""")]
    [InlineData("""{"minimumVersion":"1.4.0","expectedMinimumVersion":"1.4.0","reason":"made-up reason"}""")]
    public async Task ChangeMinimumVersion_IncompleteOrInvalidBody_IsRefusedWithoutAChange(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeMinimumVersionAsync("1.4.0", null).SucceedAsync();

        await admin
            .PutMinimumVersionAsync("ios", body?.Replace("TOO_LONG", new string('x', 201), StringComparison.Ordinal))
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        await AssertMinimumAsync(admin, "1.4.0", changeCount: 1);
    }

    [Theory]
    [InlineData("1.4.0", """{"expectedMinimumVersion":"1.4.0","reason":"made-up reason"}""")]
    [InlineData(null, """{"minimumVersion":"1.5.0","reason":"made-up reason"}""")]
    public async Task ChangeMinimumVersion_OneOfTheVersionsMissing_IsNotTakenForNone(string? before, string body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        if (before is not null)
        {
            await admin.ChangeMinimumVersionAsync(before, null).SucceedAsync();
        }

        using var response = await admin.PutMinimumVersionAsync("ios", body);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        await AssertMinimumAsync(admin, before, changeCount: before is null ? 0 : 1);
    }

    [Fact]
    public async Task ChangeMinimumVersion_UnknownPlatform_ReturnsInvalidRequest()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.ChangeMinimumVersionAsync("1.4.0", null, "windows").FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Theory]
    [InlineData("app.minimum_versions")]
    [InlineData("app.minimum_version_changes")]
    public async Task ChangeMinimumVersion_OneOfTheWritesFails_ChangesNothing(string table)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await Administration.FailWritesAsync(table, "INSERT OR UPDATE", "true", PostgresErrorCodes.RaiseException);

        using var response = await admin.ChangeMinimumVersionAsync("1.4.0", null);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertMinimumAsync(admin, null, changeCount: 0);
    }

    [Fact]
    public async Task ChangeMinimumVersion_VersionLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await StartApiAsync(lockTimeout: "00:00:00.100");
        var admin = await SignInAdminAsync(api);
        await using (await Administration.LockMinimumAppVersionsAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            await admin
                .ChangeMinimumVersionAsync("1.4.0", null)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken)
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertMinimumAsync(admin, null, changeCount: 0);
    }

    [Fact]
    public async Task ListMinimumVersions_ChangesOfADeletedAndARenamedAccount_ReturnsThemNewestFirstWithTheNamesOfNow()
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        await formerAdmin.ChangeMinimumVersionAsync("1.4.0", null, reason: "first").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeMinimumVersionAsync("1.5.0", "1.4.0", reason: "second").SucceedAsync();
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, AppVersionSteps.MinimumsPath);

        Assert.Equal(
            $$"""{"appliesWithinSeconds":60,"platforms":[{"platform":"android","minimumVersion":null,"changes":[]},{"platform":"ios","minimumVersion":"1.5.0","changes":[{"oldVersion":"1.4.0","newVersion":"1.5.0","reason":"second","changedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"changedBy":"Berta"},{"oldVersion":null,"newVersion":"1.4.0","reason":"first","changedAt":{{Start.ToUnixTimeMilliseconds()}},"changedBy":null}]}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    private Task<ApiHost> StartApiAsync(LostCommitAnswer? commits = null, string? lockTimeout = null) =>
        AdminSettingSteps.StartApiAsync(connectionString, commits, lockTimeout);

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static async Task AssertMinimumAsync(SyncTestDevice admin, string? minimumVersion, int changeCount)
    {
        var minimum = (await admin.ReadMinimumVersionsAsync()).Platforms.Single(minimum => minimum.Platform == "ios");
        Assert.Equal((minimumVersion, changeCount), (minimum.MinimumVersion, minimum.Changes.Count));
    }
}
