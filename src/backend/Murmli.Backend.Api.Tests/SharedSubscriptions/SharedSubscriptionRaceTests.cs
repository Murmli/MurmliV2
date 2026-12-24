using System.Net;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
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

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Approval_WhileThePayerLeavesOrIsDeleted_LeavesNoMemberAndRewritesItsStatus(bool isDeleted)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Task approval;
        Task dissolution;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            approval = payer.ApproveJoinAsync(join.JoinId).SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            dissolution = isDeleted ? api.DeleteMeAsync(payer.AuthUserId) : payer.LeaveSubscriptionAsync().SucceedAsync();
            await Administration.WaitForLockWaitersAsync(2);
        }

        await approval;
        await dissolution;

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

    [Fact]
    public async Task RemoveMember_WhileThePersonAcceptsAnOffer_AlsoRemovesThePersonFromThatList()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);

        Task acceptance;
        Task removal;
        await using (await Administration.LockMemberEntriesTableAsync())
        {
            acceptance = member.AcceptOfferAsync(listId).SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            removal = payer.RemoveSubscriptionMemberAsync(memberId, removesFromLists: true).SucceedAsync();
            await Administration.WaitForLockWaitersAsync(2);
        }

        await acceptance;
        await removal;
        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.False(await IsInListAsync(api, member, listId));
    }

    [Fact]
    public async Task Offer_WhileARecipientIsRemoved_LeavesTheRecipientOut()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var (removed, other) = (await SyncTestDevice.SignInAsync(api), await SyncTestDevice.SignInAsync(api));
        var memberId = await AddMemberAsync(payer, removed, secret);
        await AddMemberAsync(payer, other, secret);
        var listId = await CreateListAsync(api, payer);

        Task removal;
        Task<IReadOnlyList<string>?> offering;
        await using (await Administration.LockCreditBalanceAsync(removed.AccountId))
        {
            removal = payer.RemoveSubscriptionMemberAsync(memberId).SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            offering = payer.OfferListValidAsync(listId);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await removal;
        Assert.Equal([other.DisplayName], await offering);
    }

    [Fact]
    public async Task Offer_WhileTheSenderLeaves_CreatesNoOffer()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var sender = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, sender);
        var listId = await CreateListAsync(api, sender);

        Task leaving;
        Task<HttpResponseMessage> offering;
        await using (await Administration.LockCreditBalanceAsync(sender.AccountId))
        {
            leaving = sender.LeaveSubscriptionAsync().SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            offering = sender.OfferListAsync(listId);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await leaving;
        await offering.FailAsync(HttpStatusCode.Conflict, TestProblemTypes.NotInSharedSubscription);
        Assert.Equal(0, await CountAsync<ScopeOffer>(api));
    }

    [Fact]
    public async Task Answers_ToTheSameOffer_OnlyOneCounts()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);

        Task<HttpResponseMessage> refusal;
        Task<HttpResponseMessage> acceptance;
        await using (await Administration.LockScopeOfferRowsAsync(listId))
        {
            refusal = member.DeclineOfferAsync(listId);
            await Administration.WaitForLockWaitersAsync(1);
            acceptance = member.AcceptOfferAsync(listId);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await refusal.SucceedAsync();
        await acceptance.FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
        Assert.False(await IsInListAsync(api, member, listId));
    }

    // The dissolution writes the join of the member too, so the deletion must not hold it while it waits
    [Fact]
    public async Task DeleteAccount_WhileTheSharedSubscriptionIsDissolved_NeverDeadlocks()
    {
        // Without retries a deadlock between the two would fail one of them
        await using var api = await StartAsync(connectionString, configuration: new() { ["Database:MaxRetryCount"] = "0" });
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);

        Task dissolution;
        Task<HttpStatusCode> deletion;
        await using (await Administration.LockSharedSubscriptionRowAsync(payer.AccountId))
        {
            dissolution = payer.LeaveSubscriptionAsync().SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            deletion = api.DeleteMeAsync(member.AuthUserId);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await dissolution;
        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        Assert.Equal((0, 0), (await CountAsync<SharedSubscriptionMember>(api), await CountAsync<SharedSubscriptionJoin>(api)));
    }

    [Fact]
    public async Task DeleteAccount_WhileItsJoinIsApproved_LeavesNoMember()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Task approval;
        Task<HttpStatusCode> deletion;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            approval = payer.ApproveJoinAsync(join.JoinId).SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            deletion = api.DeleteMeAsync(person.AuthUserId);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await approval;
        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        Assert.Equal(1, await CountAsync<SharedSubscriptionMember>(api));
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

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Debit_WhileTheAccountBecomesAMember_IsPaidOnceByWhoeverPaysAtItsStart(bool isApprovalFirst)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SignInPayerAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Task approval;
        Task<CreditDebitResult> debit;
        // The approval and the debit both need the balance of the person
        await using (await Administration.LockCreditBalanceAsync(person.AccountId))
        {
            if (isApprovalFirst)
            {
                approval = payer.ApproveJoinAsync(join.JoinId).SucceedAsync();
                await Administration.WaitForLockWaitersAsync(1);
                debit = CreditSteps.DebitAsync(api, person.AccountId, "order", 1);
            }
            else
            {
                debit = CreditSteps.DebitAsync(api, person.AccountId, "order", 1);
                await Administration.WaitForLockWaitersAsync(1);
                approval = payer.ApproveJoinAsync(join.JoinId).SucceedAsync();
            }

            await Administration.WaitForLockWaitersAsync(2);
        }

        await approval;
        Assert.Equal(isApprovalFirst ? CreditDebitResult.NotCovered : CreditDebitResult.Booked, await debit);

        // The caller asks again, and then the payer pays
        await CreditSteps.DebitAsync(api, person.AccountId, "order", 1);
        Assert.Equal(isApprovalFirst ? (1, 0) : (0, 1), (await CountDebitsAsync(api, payer), await CountDebitsAsync(api, person)));
    }

    [Theory]
    [InlineData("leave")]
    [InlineData("payerLeaves")]
    [InlineData("personIsDeleted")]
    public async Task Debit_BeforeTheMembershipEnds_HoldsTheEndBackUntilThePayerHasPaid(string end)
    {
        // Without retries a deadlock between the two would fail one of them
        await using var api = await StartAsync(connectionString, configuration: new() { ["Database:MaxRetryCount"] = "0" });
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, person);

        Task<CreditDebitResult> debit;
        Task ending;
        await using (await Administration.LockCreditBalanceAsync(payer.AccountId))
        {
            debit = CreditSteps.DebitAsync(api, person.AccountId, "order", 1);
            await Administration.WaitForLockWaitersAsync(1);
            ending = end switch
            {
                "leave" => person.LeaveSubscriptionAsync().SucceedAsync(),
                "payerLeaves" => payer.LeaveSubscriptionAsync().SucceedAsync(),
                _ => DeleteAccountAsync(api, person),
            };
            await Administration.WaitForLockWaitersAsync(2);
        }

        await ending;
        Assert.Equal(CreditDebitResult.Booked, await debit);
        Assert.Equal((1, 0), (await CountDebitsAsync(api, payer), await CountDebitsAsync(api, person)));
        Assert.Equal(end == "payerLeaves" ? 0 : 1, await CountAsync<SharedSubscriptionMember>(api));
    }

    [Fact]
    public async Task Debit_WhileTheMembershipEnds_IsPaidByTheAccountItself()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SignInPayerAsync(api);
        await AddMemberAsync(payer, person);

        Task ending;
        Task<CreditDebitResult> debit;
        // The end marks the balance of the person last
        await using (await Administration.LockCreditBalanceAsync(person.AccountId))
        {
            ending = person.LeaveSubscriptionAsync().SucceedAsync();
            await Administration.WaitForLockWaitersAsync(1);
            debit = CreditSteps.DebitAsync(api, person.AccountId, "order", 1);
            await Administration.WaitForLockWaitersAsync(2);
        }

        await ending;
        Assert.Equal(CreditDebitResult.Booked, await debit);
        Assert.Equal((0, 1), (await CountDebitsAsync(api, payer), await CountDebitsAsync(api, person)));
    }

    [Fact]
    public async Task Reversal_WhileTheOrderingAccountIsDeleted_NamesNobody()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, person);
        await CreditSteps.DebitAsync(api, person.AccountId, "order", 1);

        Task<CreditBookingResult> reversal;
        await using (var deletion = await Administration.BeginUserDeletionAsync(person.AccountId))
        {
            reversal = CreditSteps.ReverseAsync(api, person.AccountId, "order");
            await Administration.WaitForLockWaitersAsync(1);
            await deletion.CommitAsync();
        }

        Assert.Equal(CreditBookingResult.Booked, await reversal);
        var orders = (await CreditQueries.ReadAsync(api, payer.AccountId)).Bookings.Where(booking => booking.ActionKind is not null).ToList();
        Assert.Equal([-1, 1], orders.Select(booking => booking.Amount).Order());
        Assert.All(orders, booking => Assert.Null(booking.OrderingAccountId));
    }

    private static async Task DeleteAccountAsync(ApiHost api, SyncTestDevice device) =>
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(device.AuthUserId));

    private static async Task<int> CountDebitsAsync(ApiHost api, SyncTestDevice device) =>
        (await CreditQueries.ReadAsync(api, device.AccountId)).Bookings.Count(booking => booking.Kind == CreditBookingKind.Debit);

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
