using System.Net;
using Murmli.Backend.Api.Credits;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Extensions;
using static Murmli.Backend.Api.Tests.Infrastructure.AccountStatusSteps;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionCreditTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const int Price = 10;

    private const int Quota = 100;

    private const int StartingCredits = 7;

    private static readonly DateTimeOffset PeriodEnd = RevenueCatSteps.Start.AddDays(30);

    private static readonly TimeSpan ClaimDuration = TimeSpan.FromMinutes(2);

    private static readonly string OneArticle = ItemRefinementSteps.CreateArticles(("Brot", null, null, "bakery"));

    private static readonly Dictionary<string, string?> ShortLockTimeout = new()
    {
        ["Billing:LockTimeout"] = "00:00:00.100",
        ["Database:MaxRetryDelay"] = "00:00:00.010",
    };

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task Orders_OfPayerAndMembers_AreDebitedFromThePayer()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        var ownBalance = await CreditSteps.GetBalanceAsync(api, members[0].AccountId);
        api.AiProvider.AnswerWithText(OneArticle);
        await AddRawItemAsync(api, payer);
        await AddRawItemAsync(api, members[0]);
        await AddRawItemAsync(api, members[0]);

        await ItemRefinementSteps.RunAsync(api);

        Assert.Equal(Quota - 3 * Price, await CreditSteps.GetBalanceAsync(api, payer.AccountId));
        Assert.Equal((3, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));
        Assert.Equal(ownBalance, await CreditSteps.GetBalanceAsync(api, members[0].AccountId));
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, members[0].AccountId));
    }

    [Fact]
    public async Task Usage_OfPayerAndMembers_IsShownToThePayerInWholePercentOfWhatIsUsed()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 2);
        await AssertUsageAsync(payer, own: 0, former: 0, (members[0], 0), (members[1], 0));

        await CreditSteps.DebitAsync(api, payer.AccountId, "order", 10);
        await CreditSteps.DebitAsync(api, members[0].AccountId, "order", 20);
        await AssertUsageAsync(payer, own: 33, former: 0, (members[0], 67), (members[1], 0));

        await CreditSteps.DebitAsync(api, members[1].AccountId, "reversed", 5);
        await CreditSteps.ReverseAsync(api, members[1].AccountId, "reversed");
        await CreditSteps.DebitAsync(api, members[1].AccountId, "kept", 50);

        await AssertUsageAsync(payer, own: 13, former: 0, (members[0], 25), (members[1], 63));
        await members[0].GetSharedSubscriptionOverviewAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
    }

    [Fact]
    public async Task Usage_OfAnEarlierPeriodAndOfFormerMembers_CountsOnlyTheRunningPeriodAndNamesNobody()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 3);
        await CreditSteps.DebitAsync(api, members[0].AccountId, "earlier", 4 * Price);
        await CreditSteps.DebitAsync(api, members[0].AccountId, "earlier-reversed", Price);
        api.TimeProvider.SetUtcNow(PeriodEnd);
        await AssertUsageAsync(payer, own: 0, former: 0, (members[0], 0), (members[1], 0), (members[2], 0));
        await SubscribeAsync(api, payer, endDay: 60, startDay: 30);

        await CreditSteps.ReverseAsync(api, members[0].AccountId, "earlier-reversed");
        foreach (var member in members)
        {
            await CreditSteps.DebitAsync(api, member.AccountId, "order", Price);
        }

        await members[1].LeaveSubscriptionAsync().SucceedAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(members[2].AuthUserId));

        await AssertUsageAsync(payer, own: 0, former: 67, (members[0], 33));
        Assert.DoesNotContain(
            (await CreditQueries.ReadAsync(api, payer.AccountId)).Bookings,
            booking => booking.OrderingAccountId == members[2].AccountId
        );
    }

    [Fact]
    public async Task Orders_WithoutCoverOfThePayer_AreCaughtUpInTheOrderOfAllItsAccounts()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 2);
        await CreditSteps.DebitAsync(api, payer.AccountId, "everything", Quota);
        await CreditSteps.GrantAsync(api, members[0].AccountId, "own", Quota);
        var ownBalance = await CreditSteps.GetBalanceAsync(api, members[0].AccountId);
        api.AiProvider.AnswerWithText(OneArticle);
        foreach (var (device, text) in new[] { (members[0], "first"), (payer, "second"), (members[1], "third") })
        {
            await AddRawItemAsync(api, device, text);
            api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        }

        await ItemRefinementSteps.RunAsync(api);
        Assert.Empty(api.AiProvider.Requests);

        await CreditSteps.GrantAsync(api, payer.AccountId, "one order", Price);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Contains("first", Assert.Single(api.AiProvider.Requests).Body, StringComparison.Ordinal);

        await CreditSteps.GrantAsync(api, payer.AccountId, "one more order", Price);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Contains("second", Assert.Single(api.AiProvider.Requests.Skip(1)).Body, StringComparison.Ordinal);
        Assert.Equal(ownBalance, await CreditSteps.GetBalanceAsync(api, members[0].AccountId));
    }

    [Theory]
    [InlineData("approval")]
    [InlineData("leave")]
    [InlineData("remove")]
    [InlineData("payerLeaves")]
    public async Task Orders_LeftWithoutCover_AreCaughtUpOnceTheAccountHasAPayerWithCover(string change)
    {
        await using var api = await StartAsync();
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        await AddRawItemAsync(api, person);
        await CreditSteps.DebitAsync(api, person.AccountId, "everything", StartingCredits);
        Func<Task<HttpResponseMessage>> applyChangeAsync;
        if (change == "approval")
        {
            var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());
            applyChangeAsync = () => payer.ApproveJoinAsync(join.JoinId);
        }
        else
        {
            var memberId = await AddMemberAsync(payer, person);
            await CreditSteps.DebitAsync(api, payer.AccountId, "everything", Quota);
            await CreditSteps.GrantAsync(api, person.AccountId, "own", Quota);
            applyChangeAsync = change switch
            {
                "leave" => () => person.LeaveSubscriptionAsync(),
                "remove" => () => payer.RemoveSubscriptionMemberAsync(memberId),
                _ => () => payer.LeaveSubscriptionAsync(),
            };
        }

        await ItemRefinementSteps.RunAsync(api);
        Assert.Empty(api.AiProvider.Requests);

        await applyChangeAsync().SucceedAsync();
        await ItemRefinementSteps.RunAsync(api);

        Assert.Single(api.AiProvider.Requests);
        var (paying, other) = change == "approval" ? (payer, person) : (person, payer);
        Assert.Equal(Quota - Price, await CreditSteps.GetBalanceAsync(api, paying.AccountId));
        Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, other.AccountId));
    }

    // Left out by its creator instead of its payer, the entry would be found again and the run would never end
    [Fact(Timeout = 30_000)]
    public async Task Orders_StartOfAMemberFailsAtTheLockedBalanceOfThePayer_OtherAccountsGoOn()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var api = await StartAsync(ShortLockTimeout);
        var (payer, members) = await SignInSharedAsync(api, 1);
        await AddRawItemAsync(api, members[0]);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        var other = await SyncTestDevice.SignInAsync(api);
        var (otherListId, _) = await AddRawItemAsync(api, other);
        api.AiProvider.AnswerWithText(OneArticle);

        await using (await Administration.LockCreditBalanceAsync(payer.AccountId))
        {
            Assert.True((await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api, cancellationToken))).IsLockTimeout());
        }

        Assert.Equal("Brot", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, otherListId)).Name);
    }

    [Fact]
    public async Task Orders_DueOrderOfAMemberFailsAtTheLockedBalanceOfThePayer_ThoseOfOtherMembersAreLeftOut()
    {
        await using var api = await StartAsync(ShortLockTimeout);
        var (payer, members) = await SignInSharedAsync(api, 2);
        foreach (var member in members)
        {
            await StartOrderOfADeletedItemAsync(api, member);
        }

        api.TimeProvider.Advance(ClaimDuration);

        await using (await Administration.LockCreditBalanceAsync(payer.AccountId))
        {
            Assert.True((await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api))).IsLockTimeout());
        }

        var openOrders = await ItemRefinementSteps.ReadRefinementsAsync(api);
        Assert.Equal((2, 1), (openOrders.Count, openOrders.Count(order => order.NextAttemptAt > api.TimeProvider.GetUtcNow())));
    }

    [Fact]
    public async Task Orders_BalanceOfThePayerIsLocked_AreLeftOutForAllItsAccountsWhileOthersGoOn()
    {
        await using var api = await StartAsync(ShortLockTimeout);
        var (payer, members) = await SignInSharedAsync(api, 2);
        foreach (var device in (SyncTestDevice[])[payer, members[1]])
        {
            await StartOrderOfADeletedItemAsync(api, device);
        }

        await AddRawItemAsync(api, members[0]);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(members[0].AuthUserId));
        api.TimeProvider.Advance(ClaimDuration);
        await AddRawItemAsync(api, members[1]);
        var other = await SyncTestDevice.SignInAsync(api);
        var (otherListId, _) = await AddRawItemAsync(api, other);
        api.AiProvider.AnswerWithText(OneArticle);

        await using (await Administration.LockCreditBalanceAsync(payer.AccountId))
        {
            Assert.True((await Assert.ThrowsAnyAsync<Exception>(() => ItemRefinementSteps.RunAsync(api))).IsLockTimeout());
        }

        Assert.Equal("Brot", Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, otherListId)).Name);
        var openOrders = await ItemRefinementSteps.ReadRefinementsAsync(api);
        Assert.Equal((3, 1), (openOrders.Count, openOrders.Count(order => order.NextAttemptAt > api.TimeProvider.GetUtcNow())));

        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((4, 3), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));
    }

    [Theory]
    [InlineData(1, -6)]
    [InlineData(StartingCredits + 2, 2)]
    public async Task Approval_Repeated_SettlesTheOwnBalanceOnce(int used, int expired)
    {
        await using var api = await StartAsync();
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.DebitAsync(api, person.AccountId, "order", used);
        await CreditSteps.GrantAsync(api, person.AccountId, "own", Quota);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());
        var bookingsOfThePayer = (await CreditQueries.ReadAsync(api, payer.AccountId)).Bookings.Count;
        var operationId = Guid.NewGuid();

        await payer.ApproveJoinAsync(join.JoinId, operationId).SucceedAsync();
        await payer.ApproveJoinAsync(join.JoinId, operationId).SucceedAsync();

        var credits = await CreditQueries.ReadAsync(api, person.AccountId);
        Assert.Equal((StartingCredits, expired), Assert.Single(credits.GetChanges(CreditSteps.StartingCreditsExpiryOperationId)));
        Assert.Single(credits.Bookings, booking => booking.Kind == CreditBookingKind.Expiry);
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, person.AccountId));
        Assert.Equal(bookingsOfThePayer, (await CreditQueries.ReadAsync(api, payer.AccountId)).Bookings.Count);
    }

    [Fact]
    public async Task Correction_OfAMember_StaysOnItsOwnBalanceThroughTheMembership()
    {
        const int credit = 5;
        const int deduction = 2;
        await using var api = await StartAsync();
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.CorrectAsync(api, person.AccountId, "before", credit);
        await AddMemberAsync(payer, person);

        Assert.Equal(CreditCorrectionResult.Booked, await CreditSteps.CorrectAsync(api, person.AccountId, "during", -deduction));
        var balancesDuring = await CreditSteps.GetBalancesAsync(api, payer.AccountId, person.AccountId);
        await person.LeaveSubscriptionAsync().SucceedAsync();
        var balancesAfterwards = await CreditSteps.GetBalancesAsync(api, payer.AccountId, person.AccountId);

        var ofThePayer = new CreditBalanceState(payer.AccountId, Quota, IsPaidByOther: false, IsRefundLocked: false);
        var ofTheMember = new CreditBalanceState(person.AccountId, credit - deduction, IsPaidByOther: true, IsRefundLocked: false);
        Assert.Equal([ofThePayer, ofTheMember], balancesDuring);
        Assert.Equal([ofThePayer, ofTheMember with { IsPaidByOther = false }], balancesAfterwards);
    }

    [Theory]
    [InlineData("decline")]
    [InlineData("withdraw")]
    [InlineData("expiry")]
    public async Task Join_EndsWithoutApproval_BooksNothing(string end)
    {
        await using var api = await StartAsync();
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var join = await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        switch (end)
        {
            case "decline":
                await payer.DeclineJoinAsync(join.JoinId).SucceedAsync();
                break;
            case "withdraw":
                await person.WithdrawJoinAsync(join.JoinId).SucceedAsync();
                break;
            default:
                api.TimeProvider.Advance(TimeSpan.FromDays(2));
                await payer.ApproveJoinAsync(join.JoinId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);
                break;
        }

        Assert.Equal(CreditBookingKind.StartingCredits, Assert.Single((await CreditQueries.ReadAsync(api, person.AccountId)).Bookings).Kind);
    }

    [Theory]
    [InlineData("leave")]
    [InlineData("payerLeaves")]
    [InlineData("memberIsDeleted")]
    [InlineData("payerIsDeleted")]
    public async Task Order_FailsAfterTheMembershipEnded_IsReversedOnceToTheBalanceThatPaid(string end)
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        var member = members[0];
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);
        await ItemRefinementSteps.AddRawItemAsync(api, member, listId);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal(Quota - Price, await CreditSteps.GetBalanceAsync(api, payer.AccountId));

        switch (end)
        {
            case "leave":
                await member.LeaveSubscriptionAsync().SucceedAsync();
                break;
            case "payerLeaves":
                await payer.LeaveSubscriptionAsync().SucceedAsync();
                break;
            default:
                Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync((end == "payerIsDeleted" ? payer : member).AuthUserId));
                break;
        }

        api.AiProvider.AnswerWithText("no result");
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);
        await ItemRefinementSteps.RunAsync(api);

        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal(end is "leave" or "payerLeaves" ? 2 : 1, api.AiProvider.Requests.Count);
        Assert.Equal(end == "payerIsDeleted" ? (0, 0) : (1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));
        Assert.Equal((0, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, member.AccountId));
        Assert.Equal(end == "payerIsDeleted" ? 0 : Quota, await CreditSteps.GetBalanceAsync(api, payer.AccountId));
    }

    [Fact]
    public async Task Order_OrderingAccountIsDeletedBeforeTheResultIsWritten_IsReversed()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, members[0], listId);
        await ItemRefinementSteps.AddRawItemAsync(api, members[0], listId);
        api.AiProvider.AnswerWithText(OneArticle);
        await Administration.FailWritesOfItemAsync("Brot", "57014");
        await ItemRefinementSteps.RunAsync(api);
        await Administration.StopFailingWritesAsync();
        Assert.Equal((1, 0), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(members[0].AuthUserId));
        api.TimeProvider.Advance(ClaimDuration);
        await ItemRefinementSteps.RunAsync(api);

        var item = Assert.Single(await ShoppingListQueries.ReadItemsAsync(api, listId));
        Assert.Equal((ItemRefinementSteps.RawText, false), (item.Name, item.AiPending));
        Assert.Empty(await ItemRefinementSteps.ReadRefinementsAsync(api));
        Assert.Equal((1, 1), await ItemRefinementSteps.CountOrderBookingsAsync(api, payer.AccountId));
    }

    [Fact]
    public async Task Debits_OfSeveralMembersAtTheSameTime_CheckTheCoverUnderOneLock()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 4);
        await CreditSteps.DebitAsync(api, payer.AccountId, "most", Quota - Price - 1);

        List<Task<CreditDebitResult>> debits;
        await using (await Administration.LockCreditBalanceAsync(payer.AccountId))
        {
            debits = [.. members.Select(member => CreditSteps.DebitAsync(api, member.AccountId, "order", Price))];
            await Administration.WaitForLockWaitersAsync(4);
        }

        Assert.Equal(
            [CreditDebitResult.Booked, CreditDebitResult.Booked, CreditDebitResult.NotCovered, CreditDebitResult.NotCovered],
            (await Task.WhenAll(debits)).Order()
        );
        Assert.Equal(1 - Price, await CreditSteps.GetBalanceAsync(api, payer.AccountId));
    }

    [Fact]
    public async Task Debit_RepeatedAfterAChangeOfPayer_IsBookedOnce()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        await CreditSteps.GrantAsync(api, members[0].AccountId, "own", Quota);
        var ownBalance = await CreditSteps.GetBalanceAsync(api, members[0].AccountId);
        Assert.Equal(CreditDebitResult.Booked, await CreditSteps.DebitAsync(api, members[0].AccountId, "order", Price));

        await members[0].LeaveSubscriptionAsync().SucceedAsync();

        Assert.Equal(CreditDebitResult.AlreadyBooked, await CreditSteps.DebitAsync(api, members[0].AccountId, "order", Price));
        Assert.Equal(ownBalance, await CreditSteps.GetBalanceAsync(api, members[0].AccountId));
        Assert.Equal(Quota - Price, await CreditSteps.GetBalanceAsync(api, payer.AccountId));
    }

    [Fact]
    public async Task Membership_WithAnOwnSubscription_LeavesTheOwnCreditsAloneUntilTheyExpire()
    {
        await using var api = await StartAsync();
        var payer = await SignInPayerAsync(api);
        var member = await SignInPayerAsync(api, endDay: 20);
        await AddMemberAsync(payer, member);
        await CreditSteps.DebitAsync(api, member.AccountId, "order", Price);
        Assert.Equal(Quota, await CreditSteps.GetBalanceAsync(api, member.AccountId));

        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(20));
        await SubscribeAsync(api, member, endDay: 50, startDay: 20);
        await CreditSteps.DebitAsync(api, member.AccountId, "second order", Price);

        var own = await CreditQueries.ReadAsync(api, member.AccountId);
        Assert.Equal([-Quota, -StartingCredits, StartingCredits, Quota, Quota], own.Bookings.Select(booking => booking.Amount).Order());

        await member.LeaveSubscriptionAsync().SucceedAsync();
        await CreditSteps.DebitAsync(api, member.AccountId, "own order", Price);

        Assert.Equal(Quota - Price, await CreditSteps.GetBalanceAsync(api, member.AccountId));
        Assert.Equal(Quota - 2 * Price, await CreditSteps.GetBalanceAsync(api, payer.AccountId));
    }

    [Fact]
    public async Task Credits_OfAMember_AreThoseOfThePayerUntilTheMembershipEnds()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        await CreditSteps.GrantAsync(api, members[0].AccountId, "own", 3);
        await CreditSteps.DebitAsync(api, payer.AccountId, "order", Price);

        var own = await ReadAsync<CreditsResponse>(payer, "/v1/credits");
        var shared = await ReadAsync<CreditsResponse>(members[0], "/v1/credits");
        await members[0].LeaveSubscriptionAsync().SucceedAsync();
        var afterwards = await ReadAsync<CreditsResponse>(members[0], "/v1/credits");

        Assert.Equal((Quota - Price, "own"), (own.Balance, own.Origin));
        Assert.Equal(new CreditPeriodResponse(Quota, PeriodEnd.ToUnixTimeMilliseconds()), own.Period);
        Assert.Equal((own.Balance, "payer", own.Period), (shared.Balance, shared.Origin, shared.Period));
        Assert.Equal(own.Lots, shared.Lots);
        Assert.Equal((3, "own"), (afterwards.Balance, afterwards.Origin));
    }

    [Fact]
    public async Task Bookings_OfTheBalanceOfThePayer_ShowEverybodyOnlyTheirOwnOrders()
    {
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 2);
        var amount = 1;
        foreach (var device in (SyncTestDevice[])[payer, .. members])
        {
            await CreditSteps.DebitAsync(api, device.AccountId, "order", amount++);
            await CreditSteps.ReverseAsync(api, device.AccountId, "order");
        }

        api.TimeProvider.SetUtcNow(PeriodEnd);

        Assert.Equal([-Quota, -StartingCredits, -1, 1, StartingCredits, Quota], await ReadAmountsAsync(payer));
        Assert.Equal([-Quota, -StartingCredits, -2, 2, StartingCredits, Quota], await ReadAmountsAsync(members[0]));
        Assert.Equal([-Quota, -StartingCredits, -3, 3, StartingCredits, Quota], await ReadAmountsAsync(members[1]));
        await members[1].LeaveSubscriptionAsync().SucceedAsync();
        Assert.Equal([-StartingCredits, StartingCredits], await ReadAmountsAsync(members[1]));
    }

    [Fact]
    public async Task Bookings_CorrectionsOfPayerAndMember_ShowEverybodyThoseOfTheBalanceThatPays()
    {
        const int payerCredit = 40;
        const int memberCredit = 50;
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        await CreditSteps.CorrectAsync(api, payer.AccountId, "credit", payerCredit);
        await CreditSteps.CorrectAsync(api, payer.AccountId, "deduction", -1);
        await CreditSteps.CorrectAsync(api, members[0].AccountId, "credit", memberCredit);

        Assert.Equal([-StartingCredits, -1, StartingCredits, payerCredit, Quota], await ReadAmountsAsync(payer));
        Assert.Equal([-StartingCredits, -1, StartingCredits, payerCredit, Quota], await ReadAmountsAsync(members[0]));
        await members[0].LeaveSubscriptionAsync().SucceedAsync();
        Assert.Equal([-StartingCredits, StartingCredits, memberCredit], await ReadAmountsAsync(members[0]));
    }

    [Theory]
    [InlineData("consumed", true)]
    [InlineData("reversed", false)]
    [InlineData("overdrawn", true)]
    [InlineData("dissolved", true)]
    [InlineData("deleted", true)]
    public async Task Refund_CreditsOnlyUsedByAMember_FollowsTheConsumptionOfTheMembers(string consumption, bool isLocked)
    {
        const int otherCredits = 5;
        await using var api = await StartAsync();
        var (payer, members) = await SignInSharedAsync(api, 1);
        await CreditSteps.GrantAsync(api, payer.AccountId, "other", otherCredits);
        await CreditSteps.DebitAsync(api, members[0].AccountId, "order", consumption == "overdrawn" ? Quota + otherCredits + 1 : 1);
        switch (consumption)
        {
            case "reversed":
                await CreditSteps.ReverseAsync(api, members[0].AccountId, "order");
                break;
            case "dissolved":
                await payer.LeaveSubscriptionAsync().SucceedAsync();
                break;
            case "deleted":
                Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(members[0].AuthUserId));
                break;
        }

        await EndSubscriptionAsync(api, payer);

        Assert.Equal(isLocked, await RevenueCatSteps.IsLockedAsync(api, payer.AccountId));
        Assert.Equal(isLocked ? 0 : otherCredits, await CreditSteps.GetBalanceAsync(api, payer.AccountId));
    }

    [Fact]
    public async Task Booking_OnTheBalanceOfThePayer_RewritesOnlyTheStatusOfMembersWhoseAnswerChanges()
    {
        await using var api = await StartAsync(new() { ["AccountStatus:BackgroundEnabled"] = "true" });
        var (payer, members) = await SignInSharedAsync(api, 2);
        await SubscribeAsync(api, members[0], endDay: 60);
        await CreditSteps.GrantAsync(api, members[1].AccountId, "own", Quota);
        api.TimeProvider.SetUtcNow(PeriodEnd + RevenueCatSteps.RenewalTolerance);
        await CreditSteps.GrantAsync(api, payer.AccountId, "rest", Price);
        await HandleChangesAsync(api);
        Assert.Equal("subscription", (await ReadStoredReasonAsync(api, members[0].AccountId)).Reason);
        Assert.Equal("credits", (await ReadStoredReasonAsync(api, members[1].AccountId)).Reason);
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await CreditSteps.DebitAsync(api, payer.AccountId, "rest", Price);
        await HandleChangesAsync(api);

        Assert.Equal("subscription", (await ReadStoredReasonAsync(api, members[0].AccountId)).Reason);
        Assert.Equal("none", (await ReadStoredReasonAsync(api, members[1].AccountId)).Reason);
        var nudgedAccountIds = (await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId is null))
            .SelectMany(notification => notification.AccountIds)
            .ToList();
        Assert.Contains(members[1].AccountId, nudgedAccountIds);
        Assert.DoesNotContain(members[0].AccountId, nudgedAccountIds);
    }

    [Fact]
    public async Task Access_SubscriptionOfThePayerEndedByTimeOnly_FollowsTheDepletionOfThePayer()
    {
        await using var api = await StartAsync(depletionTolerance: RevenueCatSteps.RenewalTolerance + TimeSpan.FromMinutes(1));
        var (payer, members) = await SignInSharedAsync(api, 1);
        api.TimeProvider.SetUtcNow(PeriodEnd + RevenueCatSteps.RenewalTolerance);
        await CreditSteps.GetBalanceAsync(api, payer.AccountId);

        var before = await RevenueCatSteps.ReadAccessReasonAsync(api, members[0].AccountId);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        Assert.Equal(
            (AccountAccessReason.Credits, AccountAccessReason.None),
            (before, await RevenueCatSteps.ReadAccessReasonAsync(api, members[0].AccountId))
        );
    }

    private static async Task AssertUsageAsync(SyncTestDevice payer, int own, int former, params (SyncTestDevice Device, int Percent)[] members)
    {
        var overview = await payer.ReadSharedSubscriptionOverviewAsync();
        Assert.Equal((own, former), (overview.OwnUsagePercent, overview.FormerMembersUsagePercent));
        Assert.Equal(
            members.Select(member => (member.Device.DisplayName, member.Percent)).Order(),
            overview.Members.Select(member => (member.Name, member.UsagePercent)).Order()
        );
    }

    private static async Task<IEnumerable<int>> ReadAmountsAsync(SyncTestDevice device) =>
        (await ReadAsync<CreditBookingListResponse>(device, "/v1/credits/bookings")).Bookings.Select(booking => booking.Amount).Order();

    private static Task<TBody> ReadAsync<TBody>(SyncTestDevice device, string path) =>
        device.SendAuthorizedAsync(HttpMethod.Get, path).ReadBodyAsync<TBody>();

    private static async Task<(Guid ListId, Guid ItemId)> AddRawItemAsync(
        ApiHost api,
        SyncTestDevice device,
        string text = ItemRefinementSteps.RawText
    )
    {
        var listId = await CreateListAsync(api, device);
        return (listId, await ItemRefinementSteps.AddRawItemAsync(api, device, listId, text));
    }

    private static async Task StartOrderOfADeletedItemAsync(ApiHost api, SyncTestDevice device)
    {
        var (listId, itemId) = await AddRawItemAsync(api, device);
        await ItemRefinementSteps.RunAsync(api);
        await ItemRefinementSteps.DeleteItemAsync(api, device, listId, itemId);
    }

    private Task<ApiHost> StartAsync(Dictionary<string, string?>? configuration = null, TimeSpan depletionTolerance = default) =>
        SharedSubscriptionSteps.StartAsync(
            connectionString,
            $$"""
            {
              "StartingCredits": {{StartingCredits}},
              "RefineShoppingListItemPrice": {{Price}},
              "SubscriptionQuota.{{ProductId}}": {{Quota}},
              "DepletionTolerance": "{{depletionTolerance}}",
              "SharedSubscriptionMaximumPersons": 5
            }
            """,
            configuration
        );
}
