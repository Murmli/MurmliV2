using System.Net;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Identity;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAccountLockEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangeAccountLock_LockedAndLifted_IsRecordedWithTheTrimmedReasons()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        var locked = await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true, " made-up reason\n").ReadBodyAsync<AdminAccountLockResponse>();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var lifted = await admin
            .ChangeAccountLockAsync(device.AccountId, isLocked: false, "another made-up reason")
            .ReadBodyAsync<AdminAccountLockResponse>();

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
    public async Task ChangeAccountLock_OwnAccount_IsRefused(bool isLocked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.ChangeAccountLockAsync(admin.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.OwnAccountNotAllowed);

        await AssertAccountLockAsync(admin, admin.AccountId, isLocked: false, []);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAccountLock_AlreadyInTheWantedState_ReturnsConflictWithoutASecondEntry(bool isLocked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        bool[] changes = isLocked ? [true] : [false, true];
        foreach (var change in changes.Reverse())
        {
            await admin.ChangeAccountLockAsync(device.AccountId, change).SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        }

        await admin.ChangeAccountLockAsync(device.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AccountLockChanged);
        await otherAdmin.ChangeAccountLockAsync(device.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AccountLockChanged);

        await AssertAccountLockAsync(admin, device.AccountId, isLocked, changes);
    }

    [Fact]
    public async Task ChangeAccountLock_AccountHasTheAdminRole_IsRefusedUntilTheRoleIsRevoked()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);

        await admin
            .ChangeAccountLockAsync(otherAdmin.AccountId, isLocked: true)
            .FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AccountHasAdminRole);

        Assert.True((await admin.ReadAccountLockAsync(otherAdmin.AccountId)).HasAdminRole);
        await AssertAccountLockAsync(admin, otherAdmin.AccountId, isLocked: false, []);
        await admin.ChangeAdminRoleAsync(otherAdmin.AccountId, isGranted: false).SucceedAsync();
        var accountLock = await admin.ChangeAccountLockAsync(otherAdmin.AccountId, isLocked: true).ReadBodyAsync<AdminAccountLockResponse>();
        Assert.Equal((true, false), (accountLock.IsLocked, accountLock.HasAdminRole));
    }

    [Fact]
    public async Task ChangeAccountLock_AdminRoleGrantedAtTheSameTime_StoresOnlyOneOfThem()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        Task<HttpResponseMessage> locking;
        Task<HttpResponseMessage> granting;
        await using (await Administration.LockUsersTableAsync())
        {
            locking = admin.ChangeAccountLockAsync(device.AccountId, isLocked: true);
            granting = otherAdmin.ChangeAdminRoleAsync(device.AccountId, isGranted: true);
            await Administration.WaitForLockWaitersAsync(2);
        }

        using var lockResponse = await locking;
        using var grantResponse = await granting;
        var isLocked = lockResponse.IsSuccessStatusCode;
        await SyncTestDevice.AssertProblemAsync(
            isLocked ? grantResponse : lockResponse,
            HttpStatusCode.Conflict,
            isLocked ? TestProblemTypes.AccountIsLocked : TestProblemTypes.AccountHasAdminRole
        );
        Assert.True((isLocked ? lockResponse : grantResponse).IsSuccessStatusCode);
        Assert.Equal(!isLocked, (await admin.ReadAdminRoleAsync(device.AccountId)).HasAdminRole);
        await AssertAccountLockAsync(admin, device.AccountId, isLocked, isLocked ? [true] : []);
    }

    [Fact]
    public async Task ChangeAccountLock_SameChangeAtTheSameTime_IsStoredOnce()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockUsersTableAsync())
        {
            changes = [admin.ChangeAccountLockAsync(device.AccountId, isLocked: true), admin.ChangeAccountLockAsync(device.AccountId, isLocked: true)];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        var responses = await Task.WhenAll(changes);
        Assert.Single(responses, response => response.StatusCode == HttpStatusCode.OK);
        var refused = Assert.Single(responses, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(refused, HttpStatusCode.Conflict, TestProblemTypes.AccountLockChanged);
        await AssertAccountLockAsync(admin, device.AccountId, isLocked: true, [true]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAccountLock_AnswerOfTheCommitIsLost_CountsAsStored(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits: commits);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        commits.CommitsUntilLoss = 1;

        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        await AssertAccountLockAsync(admin, device.AccountId, isLocked: true, [true]);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("beingDeleted")]
    [InlineData("deleted")]
    public async Task AccountLockEndpoints_AccountUnknownOrDeleted_ReturnNotFound(string state)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        var accountId = state == "unknown" ? Guid.NewGuid() : device.AccountId;
        if (state != "unknown")
        {
            api.AuthService.ResponseStatusCode = state == "deleted" ? HttpStatusCode.NoContent : HttpStatusCode.ServiceUnavailable;
            Assert.Equal(state == "deleted" ? HttpStatusCode.NoContent : HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));
        }

        await admin.GetAccountLockAsync(accountId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.ChangeAccountLockAsync(accountId, isLocked: true).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.ChangeAccountLockAsync(accountId, isLocked: false).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAccountLock_AuthorDeletedMeanwhile_ReturnsAccountGoneWithoutAChange(bool isOnlyMarked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(admin.AccountId)
            : await Administration.BeginUserDeletionAsync(admin.AccountId);
        var change = admin.ChangeAccountLockAsync(device.AccountId, isLocked: true);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        await change.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertAccountLockAsync(otherAdmin, device.AccountId, isLocked: false, []);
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
    public async Task ChangeAccountLock_IncompleteBodyOrInvalidReason_IsRefusedWithoutAChange(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await admin
            .PostAsync(
                AdminAccountLockSteps.ChangesPath,
                CreateContent(
                    body?.Replace("ACCOUNT", device.AccountId.ToString(), StringComparison.Ordinal)
                        .Replace("TOO_LONG", new string('x', 201), StringComparison.Ordinal)
                )
            )
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        await AssertAccountLockAsync(admin, device.AccountId, isLocked: false, []);
    }

    [Theory]
    [InlineData("identity.users")]
    [InlineData("identity.account_lock_changes")]
    [InlineData("billing.balances")]
    public async Task ChangeAccountLock_OneOfTheWritesFails_ChangesNothing(string table)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await Administration.FailWritesAsync(table, "INSERT OR UPDATE", "true", PostgresErrorCodes.RaiseException);

        using var response = await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertAccountLockAsync(admin, device.AccountId, isLocked: false, []);
    }

    [Fact]
    public async Task ChangeAccountLock_AccountsLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await StartApiAsync(lockTimeout: "00:00:00.100");
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using (await Administration.LockUsersTableAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            await admin
                .ChangeAccountLockAsync(device.AccountId, isLocked: true)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken)
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertAccountLockAsync(admin, device.AccountId, isLocked: false, []);
    }

    [Fact]
    public async Task GetAccountLock_ChangesOfADeletedAndARenamedAuthor_ReturnsThemNewestFirstWithTheNamesOfNow()
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await formerAdmin.ChangeAccountLockAsync(device.AccountId, isLocked: true, "first").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false, "second").SucceedAsync();
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.GetAccountLockAsync(device.AccountId);

        Assert.Equal(
            $$"""{"isLocked":false,"hasAdminRole":false,"changes":[{"isLocked":false,"reason":"second","changedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"changedBy":"Berta"},{"isLocked":true,"reason":"first","changedAt":{{Start.ToUnixTimeMilliseconds()}},"changedBy":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"accountId":null}""")]
    public async Task GetAccountLock_WithoutAccountId_ReturnsInvalidRequest(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.PostAsync(AdminAccountLockSteps.LockPath, CreateContent(body)).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task DeleteMe_AccountWithLockChanges_RemovesItsEntriesAndKeepsThoseItMade()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var formerAdmin = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeAccountLockAsync(formerAdmin.AccountId, isLocked: true).SucceedAsync();
        await admin.ChangeAccountLockAsync(formerAdmin.AccountId, isLocked: false).SucceedAsync();
        await admin.ChangeAdminRoleAsync(formerAdmin.AccountId, isGranted: true).SucceedAsync();
        await formerAdmin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        var changes = await api.QueryDatabaseAsync(context => context.Set<AccountLockChange>().ToListAsync(TestContext.Current.CancellationToken));
        Assert.Equal([(device.AccountId, (Guid?)null)], changes.Select(change => (change.AccountId, change.AuthorAccountId)));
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
            await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        }

        await admin.ChangeAccountLockAsync(lifted.AccountId, isLocked: false).SucceedAsync();

        var accounts = await admin.ReadLockedAccountsAsync();

        Assert.Equal([new AdminAccountNameResponse(anna.AccountId, "Anna"), new AdminAccountNameResponse(berta.AccountId, "Berta")], accounts);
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

    private static async Task AssertAccountLockAsync(SyncTestDevice admin, Guid accountId, bool isLocked, bool[] changes)
    {
        var accountLock = await admin.ReadAccountLockAsync(accountId);
        Assert.Equal(isLocked, accountLock.IsLocked);
        Assert.Equal(changes, accountLock.Changes.Select(change => change.IsLocked));
    }
}
