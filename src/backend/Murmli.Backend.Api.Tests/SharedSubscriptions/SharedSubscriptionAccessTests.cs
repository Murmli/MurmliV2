using Murmli.Backend.Api.Tests.Infrastructure;
using static Murmli.Backend.Api.Tests.Infrastructure.AccountStatusSteps;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionAccessTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task ApproveJoin_AccountWithOrWithoutABalance_RewritesItsStatusOnceAndNudgesItsDevices(bool hasBalance)
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        await HandleChangesAsync(api);
        if (!hasBalance)
        {
            await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(member.AccountId);
        }

        var before = await ReadStoredReasonAsync(api, member.AccountId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await AddMemberAsync(payer, member);
        await HandleChangesAsync(api);

        Assert.Equal(("none", false), before);
        Assert.Equal(("subscription", false), await ReadStoredReasonAsync(api, member.AccountId));
        var nudge = Assert.Single(await recorder.ReadCommittedAsync(_ => true));
        Assert.Equal(member.AccountId, Assert.Single(nudge.AccountIds));
        Assert.Null(nudge.OriginDeviceId);
    }

    [Theory]
    [InlineData("remove")]
    [InlineData("leave")]
    public async Task Membership_Ended_RewritesTheStatusOfTheFormerMemberOnceAndNudgesItsDevices(string operation)
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        var memberId = await AddMemberAsync(payer, member);
        await HandleChangesAsync(api);
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await (operation == "remove" ? payer.RemoveSubscriptionMemberAsync(memberId) : member.LeaveSubscriptionAsync()).SucceedAsync();
        await HandleChangesAsync(api);

        Assert.Equal(("none", false), await ReadStoredReasonAsync(api, member.AccountId));
        var nudge = Assert.Single(await recorder.ReadCommittedAsync(_ => true));
        Assert.Equal(member.AccountId, Assert.Single(nudge.AccountIds));
    }

    [Fact]
    public async Task Member_RefundLockOfItsOwnAccount_IsShownInItsStatusAndKeepsTheMembership()
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await SubscribeAndUseCreditsAsync(api, member);
        await AddMemberAsync(payer, member);

        await EndSubscriptionAsync(api, member);
        await HandleChangesAsync(api);

        Assert.Equal(("none", true), await ReadStoredReasonAsync(api, member.AccountId));
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        await member.LeaveSubscriptionAsync().SucceedAsync();
        Assert.True(await RevenueCatSteps.IsLockedAsync(api, member.AccountId));
    }

    [Fact]
    public async Task Sync_SubscriptionOfThePayerEndedByTimeOnly_RewritesTheStatusOfTheMemberBeforeItsCommands()
    {
        await using var api = await StartAsync(connectionString, """{"DepletionTolerance":"00:00:00"}""");
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        await AddMemberAsync(payer, member);
        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(30) + RevenueCatSteps.RenewalTolerance - TimeSpan.FromMilliseconds(1));
        var last = await CreateListAsync(api, member, "in time");
        var reasonBefore = (await ReadStoredReasonAsync(api, member.AccountId)).Reason;
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        var tooLate = await CreateListAsync(api, member, "too late");

        Assert.Equal((null, "accountMayNotWrite"), (last, tooLate));
        Assert.Equal(("subscription", "none"), (reasonBefore, (await ReadStoredReasonAsync(api, member.AccountId)).Reason));
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    private static async Task<string?> CreateListAsync(ApiHost api, SyncTestDevice device, string name)
    {
        var response = await device.SyncAsync(
            [.. DataTypes, SyncTestDevice.ShoppingListDataType],
            [device.CreateList(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), name)]
        );
        return Assert.Single(response.Results).Reason;
    }
}
