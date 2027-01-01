using System.Net;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAccountLockEndpointsTests(PostgresFixture postgres) : AdminLockEndpointsTests(postgres)
{
    private protected override AdminLock TestedLock => AdminLock.Account;

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAccountLock_OwnAccount_IsRefused(bool isLocked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);

        await admin.ChangeAccountLockAsync(admin.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.OwnAccountNotAllowed);

        await AssertLockAsync(admin, admin.AccountId, isLocked: false, []);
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

        Assert.True((await admin.GetLockAsync(TestedLock, otherAdmin.AccountId).ReadBodyAsync<AdminAccountLockResponse>()).HasAdminRole);
        await AssertLockAsync(admin, otherAdmin.AccountId, isLocked: false, []);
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
        await AssertLockAsync(admin, device.AccountId, isLocked, isLocked ? [true] : []);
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

        using var response = await admin.GetLockAsync(TestedLock, device.AccountId);

        Assert.Equal(
            $$"""{"isLocked":false,"hasAdminRole":false,"changes":[{"isLocked":false,"reason":"second","changedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"changedBy":"Berta"},{"isLocked":true,"reason":"first","changedAt":{{Start.ToUnixTimeMilliseconds()}},"changedBy":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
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
}
