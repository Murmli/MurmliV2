using System.Net;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAiLockEndpointsTests(PostgresFixture postgres) : AdminLockEndpointsTests(postgres)
{
    private protected override AdminLock TestedLock => AdminLock.Ai;

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ChangeAiLock_OwnAccount_IsRefused(bool isLocked)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var otherAdmin = await SignInAdminAsync(api);
        if (!isLocked)
        {
            await otherAdmin.ChangeAiLockAsync(admin.AccountId, isLocked: true).SucceedAsync();
        }

        await admin.ChangeAiLockAsync(admin.AccountId, isLocked).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.OwnAccountNotAllowed);

        await AssertLockAsync(admin, admin.AccountId, !isLocked, isLocked ? [] : [true]);
    }

    [Fact]
    public async Task GetAiLock_ChangesOfADeletedAndARenamedAuthor_ReturnsThemNewestFirstWithTheNamesOfNow()
    {
        await using var api = await StartApiAsync();
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await formerAdmin.ChangeAiLockAsync(device.AccountId, isLocked: true, "first").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await admin.ChangeAiLockAsync(device.AccountId, isLocked: false, "second").SucceedAsync();
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        using var response = await admin.GetLockAsync(TestedLock, device.AccountId);

        Assert.Equal(
            $$"""{"isLocked":false,"changes":[{"isLocked":false,"reason":"second","changedAt":{{Start.AddMinutes(1).ToUnixTimeMilliseconds()}},"changedBy":"Berta"},{"isLocked":true,"reason":"first","changedAt":{{Start.ToUnixTimeMilliseconds()}},"changedBy":null}]}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task DeleteMe_AccountWithAiLockChanges_RemovesItsEntriesAndKeepsThoseItMade()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        var formerAdmin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeAiLockAsync(formerAdmin.AccountId, isLocked: true).SucceedAsync();
        await formerAdmin.ChangeAiLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        var changes = await api.QueryDatabaseAsync(context => context.Set<AiLockChange>().ToListAsync(TestContext.Current.CancellationToken));
        Assert.Equal([(device.AccountId, (Guid?)null)], changes.Select(change => (change.AccountId, change.AuthorAccountId)));
    }
}
