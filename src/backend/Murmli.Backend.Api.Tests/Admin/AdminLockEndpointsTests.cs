using System.Net;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Admin;

public abstract class AdminLockEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    protected static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private protected abstract AdminLock TestedLock { get; }

    private protected DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangeLock_LockedAndLifted_IsRecordedWithTheTrimmedReasons()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        var locked = await admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true, " made-up reason\n").ReadBodyAsync<AdminLock.State>();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var lifted = await admin
            .ChangeLockAsync(TestedLock, device.AccountId, isLocked: false, "another made-up reason")
            .ReadBodyAsync<AdminLock.State>();

        var first = new AdminLockChangeResponse(IsLocked: true, "made-up reason", Start.ToUnixTimeMilliseconds(), admin.DisplayName);
        Assert.True(locked.IsLocked);
        Assert.Equal([first], locked.Changes);
        Assert.False(lifted.IsLocked);
        Assert.Equal(
            [
                new AdminLockChangeResponse(
                    IsLocked: false,
                    "another made-up reason",
                    Start.AddMinutes(1).ToUnixTimeMilliseconds(),
                    admin.DisplayName
                ),
                first,
            ],
            lifted.Changes
        );
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeLock_AlreadyInTheWantedState_ReturnsConflictWithoutASecondEntry(bool isLocked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        bool[] changes = isLocked ? [true] : [false, true];
        foreach (var change in changes.Reverse())
        {
            await admin.ChangeLockAsync(TestedLock, device.AccountId, change).SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        }

        await admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestedLock.ChangedProblemType);
        await otherAdmin.ChangeLockAsync(TestedLock, device.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestedLock.ChangedProblemType);

        await AssertLockAsync(admin, device.AccountId, isLocked, changes);
    }

    [Fact]
    public async Task ChangeLock_SameChangeAtTheSameTime_IsStoredOnce()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockUsersTableAsync())
        {
            changes =
            [
                admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true),
                admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true),
            ];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        var responses = await Task.WhenAll(changes);
        Assert.Single(responses, response => response.StatusCode == HttpStatusCode.OK);
        var refused = Assert.Single(responses, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(refused, HttpStatusCode.Conflict, TestedLock.ChangedProblemType);
        await AssertLockAsync(admin, device.AccountId, isLocked: true, [true]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeLock_AnswerOfTheCommitIsLost_CountsAsStored(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits: commits);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        commits.CommitsUntilLoss = 1;

        await admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        await AssertLockAsync(admin, device.AccountId, isLocked: true, [true]);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("beingDeleted")]
    [InlineData("deleted")]
    public async Task LockEndpoints_AccountUnknownOrDeleted_ReturnNotFound(string state)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true).SucceedAsync();
        var accountId = await AdminAccountSteps.EndAccountAsync(api, device, state);

        await admin.GetLockAsync(TestedLock, accountId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.ChangeLockAsync(TestedLock, accountId, isLocked: true).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.ChangeLockAsync(TestedLock, accountId, isLocked: false).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeLock_AuthorDeletedMeanwhile_ReturnsAccountGoneWithoutAChange(bool isOnlyMarked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(admin.AccountId)
            : await Administration.BeginUserDeletionAsync(admin.AccountId);
        var change = admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        await change.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertLockAsync(otherAdmin, device.AccountId, isLocked: false, []);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"isLocked":true,"reason":"made-up reason"}""")]
    [InlineData("""{"accountId":"ACCOUNT","reason":"made-up reason"}""")]
    [InlineData("""{"accountId":"ACCOUNT","isLocked":null,"reason":"made-up reason"}""")]
    [InlineData("""{"accountId":"ACCOUNT","isLocked":true}""")]
    [InlineData("""{"accountId":"ACCOUNT","isLocked":true,"reason":" \n "}""")]
    [InlineData("""{"accountId":"ACCOUNT","isLocked":true,"reason":"TOO_LONG"}""")]
    [InlineData("""{"accountId":"ACCOUNT","isLocked":false}""")]
    [InlineData("""{"accountId":"ACCOUNT","isLocked":false,"reason":" \n "}""")]
    public async Task ChangeLock_IncompleteBodyOrInvalidReason_IsRefusedWithoutAChange(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await admin
            .PostJsonAsync(
                TestedLock.ChangesPath,
                body?.Replace("ACCOUNT", device.AccountId.ToString(), StringComparison.Ordinal)
                    .Replace("TOO_LONG", new string('x', 201), StringComparison.Ordinal)
            )
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        await AssertLockAsync(admin, device.AccountId, isLocked: false, []);
    }

    [Theory]
    [InlineData("identity.users")]
    [InlineData("CHANGES")]
    [InlineData("billing.balances")]
    public async Task ChangeLock_OneOfTheWritesFails_ChangesNothing(string table)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await Administration.FailWritesAsync(
            table.Replace("CHANGES", TestedLock.ChangesTable, StringComparison.Ordinal),
            "INSERT OR UPDATE",
            "true",
            PostgresErrorCodes.RaiseException
        );

        using var response = await admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertLockAsync(admin, device.AccountId, isLocked: false, []);
    }

    [Fact]
    public async Task ChangeLock_AccountsLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await StartApiAsync(lockTimeout: "00:00:00.100");
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using (await Administration.LockUsersTableAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            await admin
                .ChangeLockAsync(TestedLock, device.AccountId, isLocked: true)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken)
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertLockAsync(admin, device.AccountId, isLocked: false, []);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"accountId":null}""")]
    public async Task GetLock_WithoutAccountId_ReturnsInvalidRequest(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.PostJsonAsync(TestedLock.LockPath, body).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task GetLockedAccounts_SeveralAccounts_ListsThoseWithTheLockByName()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var berta = await AdminAccountSteps.SignInAsync(api, "Berta");
        var anna = await AdminAccountSteps.SignInAsync(api, "Anna");
        var lifted = await AdminAccountSteps.SignInAsync(api, "Lifted");
        await AdminAccountSteps.SignInAsync(api, "Never locked");
        foreach (var device in (SyncTestDevice[])[berta, anna, lifted])
        {
            await admin.ChangeLockAsync(TestedLock, device.AccountId, isLocked: true).SucceedAsync();
        }

        await admin.ChangeLockAsync(TestedLock, lifted.AccountId, isLocked: false).SucceedAsync();

        var accounts = await admin.ReadLockedAccountsAsync(TestedLock);

        Assert.Equal([new AdminAccountNameResponse(anna.AccountId, "Anna"), new AdminAccountNameResponse(berta.AccountId, "Berta")], accounts);
    }

    private protected Task<ApiHost> StartApiAsync(LostCommitAnswer? commits = null, string? lockTimeout = null) =>
        AdminSettingSteps.StartApiAsync(connectionString, commits, lockTimeout);

    private protected Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private protected async Task AssertLockAsync(SyncTestDevice admin, Guid accountId, bool isLocked, bool[] changes)
    {
        var accountLock = await admin.ReadLockAsync(TestedLock, accountId);
        Assert.Equal(isLocked, accountLock.IsLocked);
        Assert.Equal(changes, accountLock.Changes.Select(change => change.IsLocked));
    }
}
