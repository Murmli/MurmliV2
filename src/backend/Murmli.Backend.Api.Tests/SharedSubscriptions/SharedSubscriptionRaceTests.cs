using System.Net;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionRaceTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task Approvals_AtTheSameTime_StayWithinTheMaximum()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var joinIds = new List<Guid>();
        for (var index = 0; index < 4; index++)
        {
            joinIds.Add((await (await SyncTestDevice.SignInAsync(api)).RequestJoinValidAsync(secret)).JoinId);
        }

        List<Task<HttpResponseMessage>> approvals;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            approvals = [.. joinIds.Select(joinId => payer.ApproveJoinAsync(joinId))];
            await Administration.WaitForLockWaitersAsync(4);
        }

        Assert.Equal(
            [HttpStatusCode.NoContent, HttpStatusCode.NoContent, HttpStatusCode.Conflict, HttpStatusCode.Conflict],
            (await ReadStatusCodesAsync(approvals)).Order()
        );
        Assert.Equal(2, (await payer.ReadSharedSubscriptionOverviewAsync()).Members.Count);
    }

    [Fact]
    public async Task Approvals_OfTheSameAccountInTwoSharedSubscriptions_OnlyOneSucceeds()
    {
        await using var api = await StartAsync(connectionString);
        var person = await SyncTestDevice.SignInAsync(api);
        var waiting = new List<(SyncTestDevice Payer, Guid JoinId)>();
        for (var index = 0; index < 2; index++)
        {
            var payer = await SignInPayerAsync(api);
            await person.RequestJoinAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret()).SucceedAsync();
            waiting.Add((payer, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Joins).JoinId));
        }

        List<Task<HttpResponseMessage>> approvals;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            approvals = [.. waiting.Select(join => join.Payer.ApproveJoinAsync(join.JoinId))];
            await Administration.WaitForLockWaitersAsync(2);
        }

        Assert.Equal([HttpStatusCode.NoContent, HttpStatusCode.Conflict], (await ReadStatusCodesAsync(approvals)).Order());
        Assert.Equal("member", (await person.ReadSharedSubscriptionAsync()).Role);
    }

    [Fact]
    public async Task Approval_WhileTheAccountInvitesForTheFirstTime_OnlyOneSucceeds()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var subscriber = await SignInPayerAsync(api);
        var join = await subscriber.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Task<HttpResponseMessage> approval;
        Task<HttpResponseMessage> invitation;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            approval = payer.ApproveJoinAsync(join.JoinId);
            await Administration.WaitForLockWaitersAsync(1);
            invitation = subscriber.InviteToSubscriptionAsync();
            await Administration.WaitForLockWaitersAsync(2);
        }

        await approval.SucceedAsync();
        await invitation.FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        Assert.Equal(1, await CountAsync<SharedSubscription>(api));
    }

    [Fact]
    public async Task Approval_WhileTheJoinIsWithdrawn_LeavesNoMember()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Task<HttpResponseMessage> withdrawal;
        Task<HttpResponseMessage> approval;
        await using (await Administration.LockSharedSubscriptionJoinRowAsync(join.JoinId))
        {
            withdrawal = person.WithdrawJoinAsync(join.JoinId);
            await Administration.WaitForLockWaitersAsync(1);
            approval = payer.ApproveJoinAsync(join.JoinId);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await withdrawal.SucceedAsync();
        await approval.FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);
        Assert.Equal(1, await CountAsync<SharedSubscriptionMember>(api));
    }

    [Fact]
    public async Task Approval_WhileThePayerLeaves_LeavesNoMemberAndRewritesItsStatus()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Task approval;
        Task leaving;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            approval = payer.ApproveJoinAsync(join.JoinId).SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            leaving = payer.LeaveSubscriptionAsync().SucceedAsync();
            await Administration.WaitForLockWaitersAsync(2);
        }

        await approval;
        await leaving;

        Assert.Equal((0, 0), (await CountAsync<SharedSubscription>(api), await CountAsync<SharedSubscriptionMember>(api)));
        Assert.Equal("none", (await person.ReadSharedSubscriptionAsync()).Role);
        Assert.Contains(await ReadMarkedAccountIdsAsync(api), accountId => accountId == person.AccountId);
    }

    [Fact]
    public async Task RemoveMember_WhileTheMemberLeaves_OnlyOneEndsTheMembership()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member);

        Task<HttpResponseMessage> removal;
        Task<HttpResponseMessage> leaving;
        await using (await Administration.LockCreditBalanceAsync(member.AccountId))
        {
            removal = payer.RemoveSubscriptionMemberAsync(memberId);
            await Administration.WaitForLockWaitersAsync(1);
            leaving = member.LeaveSubscriptionAsync();
            await Administration.WaitForLockWaitersAsync(2);
        }

        await removal.SucceedAsync();
        await leaving.FailAsync(HttpStatusCode.Conflict, TestProblemTypes.NotInSharedSubscription);
        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Approval_WhileTheAccountIsDeleted_LeavesNoMember(bool isOnlyMarked)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(person.AccountId)
            : await Administration.BeginUserDeletionAsync(person.AccountId);
        var approval = payer.ApproveJoinAsync(join.JoinId);
        await Administration.WaitForLockWaitersAsync(1);
        await deletion.CommitAsync();
        await deletion.DisposeAsync();

        await approval.FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);
        Assert.Equal(1, await CountAsync<SharedSubscriptionMember>(api));
    }

    private static Task<List<Guid>> ReadMarkedAccountIdsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context
                .Set<CreditBalance>()
                .Where(balance => balance.AccessChangeId != null)
                .Select(balance => balance.AccountId)
                .ToListAsync(TestContext.Current.CancellationToken)
        );

    private static async Task<HttpStatusCode[]> ReadStatusCodesAsync(IEnumerable<Task<HttpResponseMessage>> requests)
    {
        var responses = await Task.WhenAll(requests);
        foreach (var response in responses)
        {
            response.Dispose();
        }

        return [.. responses.Select(response => response.StatusCode)];
    }
}
