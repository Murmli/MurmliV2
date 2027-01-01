using System.Net;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Identity;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminRoleEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AccessPath = "/v1/admin/access";

    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ChangeAdminRole_Granted_GivesAccessWithTheNextRequestAndIsRecorded()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        Assert.Equal(HttpStatusCode.Forbidden, await RequestAccessAsync(device));

        var role = await admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true).ReadBodyAsync<AdminRoleResponse>();

        Assert.Equal(HttpStatusCode.NoContent, await RequestAccessAsync(device));
        Assert.True(role.HasAdminRole);
        Assert.Equal([new AdminRoleChangeResponse(IsGranted: true, Start.ToUnixTimeMilliseconds(), admin.DisplayName)], role.Changes);
        await AssertRoleAsync(device, device.AccountId, hasAdminRole: true, [true]);
    }

    [Fact]
    public async Task ChangeAdminRole_Revoked_EndsAccessWithTheNextRequestAndIsRecorded()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        Assert.Equal(HttpStatusCode.NoContent, await RequestAccessAsync(otherAdmin));

        var role = await admin.ChangeAdminRoleAsync(otherAdmin.AccountId, isGranted: false).ReadBodyAsync<AdminRoleResponse>();

        Assert.Equal(HttpStatusCode.Forbidden, await RequestAccessAsync(otherAdmin));
        Assert.False(role.HasAdminRole);
        Assert.Equal([new AdminRoleChangeResponse(IsGranted: false, Start.ToUnixTimeMilliseconds(), admin.DisplayName)], role.Changes);
        await AssertRoleAsync(admin, otherAdmin.AccountId, hasAdminRole: false, [false]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAdminRole_OwnAccount_IsRefused(bool isGranted)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin
            .ChangeAdminRoleAsync(admin.AccountId, isGranted)
            .FailAsync(HttpStatusCode.Conflict, TestProblemTypes.OwnAccountNotAllowed);

        await AssertRoleAsync(admin, admin.AccountId, hasAdminRole: true, []);
    }

    [Theory]
    [InlineData(2)]
    [InlineData(3)]
    public async Task ChangeAdminRole_AdminsRevokeInACircleAtTheSameTime_LeavesAtLeastOne(int count)
    {
        await using var api = await StartApiAsync();
        var admins = new List<SyncTestDevice>();
        while (admins.Count < count)
        {
            admins.Add(await SignInAdminAsync(api));
        }

        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockUsersTableAsync())
        {
            changes = [.. admins.Select((admin, index) => admin.ChangeAdminRoleAsync(admins[(index + 1) % count].AccountId, isGranted: false))];
            await Administration.WaitForLockWaitersAsync(count);
        }

        var responses = await Task.WhenAll(changes);
        var refused = responses.Where(response => !response.IsSuccessStatusCode).ToList();
        await Assert.AllAsync(
            refused,
            response => SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AdminRoleChanged)
        );
        Assert.NotEmpty(refused);
        Assert.Equal(refused.Count, await CountAdminsAsync(api));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAdminRole_AlreadyInTheWantedState_ReturnsConflictWithoutASecondEntry(bool isGranted)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = isGranted ? await SyncTestDevice.SignInAsync(api, firstSync: false) : await SignInAdminAsync(api);
        await admin.ChangeAdminRoleAsync(device.AccountId, isGranted).SucceedAsync();

        await admin.ChangeAdminRoleAsync(device.AccountId, isGranted).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AdminRoleChanged);
        await otherAdmin.ChangeAdminRoleAsync(device.AccountId, isGranted).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AdminRoleChanged);

        await AssertRoleAsync(admin, device.AccountId, isGranted, [isGranted]);
    }

    [Fact]
    public async Task ChangeAdminRole_GrantedToALockedAccount_IsRefusedUntilTheLockIsLifted()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AccountIsLocked);
        var refusal = await Assert.ThrowsAsync<PostgresException>(() => Administration.SetAdminAccessAsync(device.AccountId, hasAdminAccess: true));

        Assert.Equal("ck_users_lock", refusal.ConstraintName);
        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: false, []);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        await admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true).SucceedAsync();
    }

    [Fact]
    public async Task ChangeAdminRole_ChangedInTheDatabase_ReturnsConflictAndStaysOutOfTheProtocol()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SignInAdminAsync(api);

        await admin
            .ChangeAdminRoleAsync(device.AccountId, isGranted: true)
            .FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AdminRoleChanged);

        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: true, []);
    }

    [Fact]
    public async Task ChangeAdminRole_SameChangeAtTheSameTime_IsStoredOnce()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockUsersTableAsync())
        {
            changes =
            [
                admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true),
                admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true),
            ];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        var responses = await Task.WhenAll(changes);
        Assert.Single(responses, response => response.StatusCode == HttpStatusCode.OK);
        var refused = Assert.Single(responses, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(refused, HttpStatusCode.Conflict, TestProblemTypes.AdminRoleChanged);
        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: true, [true]);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAdminRole_AnswerOfTheCommitIsLost_CountsAsStored(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartApiAsync(commits: commits);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        commits.CommitsUntilLoss = 1;

        await admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: true, [true]);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("beingDeleted")]
    [InlineData("deleted")]
    public async Task AdminRoleEndpoints_AccountUnknownOrDeleted_ReturnNotFound(string state)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SignInAdminAsync(api);
        var accountId = state == "unknown" ? Guid.NewGuid() : device.AccountId;
        if (state != "unknown")
        {
            api.AuthService.ResponseStatusCode = state == "deleted" ? HttpStatusCode.NoContent : HttpStatusCode.ServiceUnavailable;
            Assert.Equal(state == "deleted" ? HttpStatusCode.NoContent : HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));
        }

        await admin.GetAdminRoleAsync(accountId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.ChangeAdminRoleAsync(accountId, isGranted: true).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        await admin.ChangeAdminRoleAsync(accountId, isGranted: false).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
    }

    [Fact]
    public async Task ChangeAdminRole_DeletionBeginsMeanwhile_DoesNotGrantIt()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var deletion = await Administration.BeginUserDeletionMarkerAsync(device.AccountId);
        var change = admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        await change.FailAsync(HttpStatusCode.NotFound, TestProblemTypes.AccountNotFound);
        Assert.Equal(1, await CountAdminsAsync(api));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAdminRole_AuthorDeletedMeanwhile_ReturnsAccountGoneWithoutAChange(bool isOnlyMarked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(admin.AccountId)
            : await Administration.BeginUserDeletionAsync(admin.AccountId);
        var change = admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        await change.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertRoleAsync(otherAdmin, device.AccountId, hasAdminRole: false, []);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"isGranted":true}""")]
    [InlineData("""{"accountId":null,"isGranted":true}""")]
    [InlineData("""{"accountId":"ACCOUNT"}""")]
    [InlineData("""{"accountId":"ACCOUNT","isGranted":null}""")]
    public async Task ChangeAdminRole_IncompleteBody_IsRefusedWithoutAChange(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await admin
            .PostAsync(AdminRoleSteps.ChangesPath, CreateContent(body?.Replace("ACCOUNT", device.AccountId.ToString())))
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: false, []);
    }

    [Theory]
    [InlineData("identity.users")]
    [InlineData("identity.admin_role_changes")]
    public async Task ChangeAdminRole_OneOfTheWritesFails_ChangesNothing(string table)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await Administration.FailWritesAsync(table, "INSERT OR UPDATE", "true", PostgresErrorCodes.RaiseException);

        using var response = await admin.ChangeAdminRoleAsync(device.AccountId, isGranted: true);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: false, []);
    }

    [Fact]
    public async Task ChangeAdminRole_AccountsLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await StartApiAsync(lockTimeout: "00:00:00.100");
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using (await Administration.LockUsersTableAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            await admin
                .ChangeAdminRoleAsync(device.AccountId, isGranted: true)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken)
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertRoleAsync(admin, device.AccountId, hasAdminRole: false, []);
    }

    [Fact]
    public async Task GetAdminRole_ChangesOfADeletedAndARenamedAuthor_ReturnsThemNewestFirstWithTheNamesOfNow()
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await formerAdmin.ChangeAdminRoleAsync(device.AccountId, isGranted: true).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeAdminRoleAsync(device.AccountId, isGranted: false).SucceedAsync();
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.GetAdminRoleAsync(device.AccountId);

        Assert.Equal(
            $$"""{"hasAdminRole":false,"changes":[{"isGranted":false,"changedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"changedBy":"Berta"},{"isGranted":true,"changedAt":{{Start.ToUnixTimeMilliseconds()}},"changedBy":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"accountId":null}""")]
    public async Task GetAdminRole_WithoutAccountId_ReturnsInvalidRequest(string? body)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.PostAsync(AdminRoleSteps.RolePath, CreateContent(body)).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task DeleteMe_AccountWithRoleChanges_RemovesItsEntriesAndKeepsThoseItMade()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var formerAdmin = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeAdminRoleAsync(formerAdmin.AccountId, isGranted: true).SucceedAsync();
        await formerAdmin.ChangeAdminRoleAsync(device.AccountId, isGranted: true).SucceedAsync();

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        var changes = await api.QueryDatabaseAsync(context =>
            context.Set<AdminRoleChange>().ToListAsync(TestContext.Current.CancellationToken)
        );
        Assert.Equal([(device.AccountId, (Guid?)null)], changes.Select(change => (change.AccountId, change.AuthorAccountId)));
    }

    [Fact]
    public async Task GetAdmins_SeveralAccounts_ListsThoseWithTheRoleByNameAndCreation()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        var olderAnna = await SignInAdminAsync(api, "Anna");
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var newerAnna = await SignInAdminAsync(api, "Anna");
        var nameless = await SignInAdminAsync(api);
        await Administration.ClearDisplayNameAsync(nameless.AccountId);
        await AdminAccountSteps.SignInAsync(api, "Never an admin");
        var formerAdmin = await SignInAdminAsync(api, "Former admin");
        await admin.ChangeAdminRoleAsync(formerAdmin.AccountId, isGranted: false).SucceedAsync();
        var leavingAdmin = await SignInAdminAsync(api, "Leaving admin");
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(leavingAdmin.AuthUserId));

        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, AdminRoleSteps.AdminsPath);

        Assert.Equal(
            $$"""{"accounts":[{"accountId":"{{olderAnna.AccountId}}","displayName":"Anna"},{"accountId":"{{newerAnna.AccountId}}","displayName":"Anna"},{"accountId":"{{admin.AccountId}}","displayName":"Berta"},{"accountId":"{{nameless.AccountId}}","displayName":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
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

    private async Task<SyncTestDevice> SignInAdminAsync(ApiHost api, string displayName)
    {
        var admin = await SignInAdminAsync(api);
        await admin.SetDisplayNameAsync(displayName).SucceedAsync();
        return admin;
    }

    private static StringContent? CreateContent(string? body) => body is null ? null : new StringContent(body, Encoding.UTF8, "application/json");

    private static async Task<HttpStatusCode> RequestAccessAsync(SyncTestDevice device)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, AccessPath);
        return response.StatusCode;
    }

    private static Task<int> CountAdminsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context.Users.CountAsync(user => user.Roles.Contains(UserRole.Admin), TestContext.Current.CancellationToken)
        );

    private static async Task AssertRoleAsync(SyncTestDevice admin, Guid accountId, bool hasAdminRole, bool[] changes)
    {
        var role = await admin.ReadAdminRoleAsync(accountId);
        Assert.Equal(hasAdminRole, role.HasAdminRole);
        Assert.Equal(changes, role.Changes.Select(change => change.IsGranted));
    }
}
