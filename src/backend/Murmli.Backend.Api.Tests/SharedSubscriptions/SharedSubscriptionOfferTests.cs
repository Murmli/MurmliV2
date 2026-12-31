using System.Net;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionOfferTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly TimeSpan OfferLifetime = TimeSpan.FromDays(5);

    private static readonly TimeSpan EndedOfferRetention = TimeSpan.FromDays(46);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task Offer_OfThePayer_ReachesEveryMemberAndNamesThem()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, first, second) = await SignInGroupAsync(api);
        var listId = await CreateListAsync(api, payer, "Groceries");

        var recipients = await payer.OfferListValidAsync(listId);

        Assert.Equal(new[] { first.DisplayName, second.DisplayName }.Order(StringComparer.Ordinal), recipients!.Order(StringComparer.Ordinal));
        var expiresAt = (api.TimeProvider.GetUtcNow() + OfferLifetime).ToUnixTimeMilliseconds();
        foreach (var member in new[] { first, second })
        {
            Assert.Equal(
                new ScopeOfferResponse(listId, "shoppingList", "Groceries", payer.DisplayName, IsDeclined: false, expiresAt),
                Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers)
            );
            Assert.False(await IsInListAsync(api, member, listId));
        }

        Assert.Empty((await payer.ReadSharedSubscriptionAsync()).Offers);
    }

    [Fact]
    public async Task Offer_OfAMember_ReachesThePayerAndTheOtherMemberWithoutNamingThem()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, sender, other) = await SignInGroupAsync(api);
        var listId = await CreateListAsync(api, sender);

        Assert.Null(await sender.OfferListValidAsync(listId));

        Assert.Equal(sender.DisplayName, Assert.Single((await payer.ReadSharedSubscriptionAsync()).Offers).SenderName);
        Assert.Equal(sender.DisplayName, Assert.Single((await other.ReadSharedSubscriptionAsync()).Offers).SenderName);
        await payer.AcceptOfferAsync(listId).SucceedAsync();
        Assert.True(await IsInListAsync(api, payer, listId));
    }

    [Fact]
    public async Task Offer_PersonsInTheListAndLaterMembers_GetNone()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var (listMember, later) = (await SyncTestDevice.SignInAsync(api), await SyncTestDevice.SignInAsync(api));
        await AddMemberAsync(payer, listMember);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, listMember, listId);

        Assert.Equal([], await payer.OfferListValidAsync(listId));

        await AddMemberAsync(payer, later);
        Assert.Empty((await listMember.ReadSharedSubscriptionAsync()).Offers);
        Assert.Empty((await later.ReadSharedSubscriptionAsync()).Offers);
        await later.AcceptOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
        Assert.Equal([later.DisplayName], await payer.OfferListValidAsync(listId));
    }

    [Fact]
    public async Task Offer_WithoutTheRightToOffer_IsRejected()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, member, other) = await SignInGroupAsync(api);
        var outsider = await SignInPayerAsync(api);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);

        await payer.OfferListAsync(payer.PersonalScopeId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        await outsider.OfferListAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        await member.OfferListAsync(listId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        await outsider
            .OfferListAsync(await CreateListAsync(api, outsider))
            .FailAsync(HttpStatusCode.Conflict, TestProblemTypes.NotInSharedSubscription);
        Assert.Empty((await other.ReadSharedSubscriptionAsync()).Offers);
    }

    [Fact]
    public async Task Offer_OwnerWithoutTheRightToShare_IsRejected()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await SubscribeAndUseCreditsAsync(api, member);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, member);
        await EndSubscriptionAsync(api, member);
        await member.CreateInvitationAsync(listId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotShare);

        await member.OfferListAsync(listId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotShare);

        Assert.Equal(0, await CountAsync<ScopeOffer>(api));
    }

    [Fact]
    public async Task Accept_OpenOffer_JoinsTheListAndNotifiesItsMembers()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, member, _) = await SignInGroupAsync(api);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);
        var version = (await SharedScopeQueries.ReadScopeAsync(api, listId))!.Version;
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await member.AcceptOfferAsync(listId).SucceedAsync();

        var notification = Assert.Single(await recorder.ReadCommittedAsync(_ => true));
        Assert.Equal(new[] { payer.AccountId, member.AccountId }.Order(), notification.AccountIds.Order());
        Assert.Equal(version + 1, (await SharedScopeQueries.ReadScopeAsync(api, listId))!.Version);
        Assert.Contains((await member.SyncShoppingAsync()).Scopes, scope => scope.ScopeId == listId);
        Assert.Empty((await member.ReadSharedSubscriptionAsync()).Offers);
    }

    [Fact]
    public async Task Accept_AccountThatNeverSynced_JoinsTheList()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);

        await member.AcceptOfferAsync(listId).SucceedAsync();

        Assert.True(await IsInListAsync(api, member, listId));
    }

    [Fact]
    public async Task Decline_OpenOffer_ChangesNothingInTheListAndAllowsANewOffer()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);
        var offer = Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers);
        var version = (await SharedScopeQueries.ReadScopeAsync(api, listId))!.Version;

        await member.DeclineOfferAsync(listId).SucceedAsync();

        Assert.False(await IsInListAsync(api, member, listId));
        Assert.Equal(version, (await SharedScopeQueries.ReadScopeAsync(api, listId))!.Version);
        Assert.Equal(offer with { IsDeclined = true }, Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers));
        await member.AcceptOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
        await member.DeclineOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);

        Assert.Equal([member.DisplayName], await payer.OfferListValidAsync(listId));
        await member.AcceptOfferAsync(listId).SucceedAsync();
        Assert.True(await IsInListAsync(api, member, listId));
    }

    [Fact]
    public async Task Answer_OfAnotherAccount_ChangesNothing()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var otherPayer = await SignInPayerAsync(api);
        await otherPayer.InviteToSubscriptionValidAsync();
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);

        foreach (var device in new[] { otherPayer, await SyncTestDevice.SignInAsync(api) })
        {
            await device.AcceptOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
            await device.DeclineOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
            Assert.False(await IsInListAsync(api, device, listId));
        }

        Assert.False(Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers).IsDeclined);
    }

    [Theory]
    [InlineData("Sync:DataTypes:shoppingList:MaxMembersPerScope", "2", TestProblemTypes.ScopeFull)]
    [InlineData("Sync:Membership:MaxForeignScopesPerAccount", "1", TestProblemTypes.MembershipLimitReached)]
    public async Task Accept_LimitReached_LeavesTheOfferOpenThatItselfTookNoPlace(string limit, string value, string problemType)
    {
        await using var api = await StartAsync(connectionString, configuration: new() { [limit] = value });
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var other = await SignInPayerAsync(api);
        var listId = await CreateListAsync(api, payer);
        var otherListId = await CreateListAsync(api, other);
        await payer.OfferListValidAsync(listId);
        await SharingSteps.AddMemberAsync(api, payer, other, listId);
        await SharingSteps.AddMemberAsync(api, other, member, otherListId);

        await member.AcceptOfferAsync(listId).FailAsync(HttpStatusCode.Conflict, problemType);

        Assert.False(await IsInListAsync(api, member, listId));
        Assert.False(Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers).IsDeclined);
        await other.LeaveValidAsync(listId);
        await member.LeaveValidAsync(otherListId);
        await member.AcceptOfferAsync(listId).SucceedAsync();
        Assert.True(await IsInListAsync(api, member, listId));
    }

    [Theory]
    [InlineData("deletedList", true)]
    [InlineData("expiry", true)]
    [InlineData("newOwner", true)]
    [InlineData("senderIsRemoved", true)]
    [InlineData("senderLeaves", true)]
    [InlineData("sharingOfTheListEnds", true)]
    [InlineData("recipientIsRemovedFromTheList", false)]
    [InlineData("recipientLeaves", false)]
    public async Task Offer_Ended_IsNeitherShownNorAnswered(string end, bool endsForEveryRecipient)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var (sender, recipient) = (await SyncTestDevice.SignInAsync(api), await SyncTestDevice.SignInAsync(api));
        var senderMemberId = await AddMemberAsync(payer, sender);
        await AddMemberAsync(payer, recipient);
        var listId = await CreateListAsync(api, sender);
        await sender.OfferListValidAsync(listId);
        await payer.DeclineOfferAsync(listId).SucceedAsync();

        switch (end)
        {
            case "deletedList":
                await sender.SyncShoppingAsync(sender.DeleteList(listId, api.TimeProvider.GetUtcNow()));
                break;
            case "expiry":
                api.TimeProvider.Advance(OfferLifetime - TimeSpan.FromMilliseconds(1));
                Assert.Single((await payer.ReadSharedSubscriptionAsync()).Offers);
                Assert.Single((await recipient.ReadSharedSubscriptionAsync()).Offers);
                api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
                break;
            case "newOwner":
                var nextOwner = await SignInPayerAsync(api);
                await sender.OfferOwnershipValidAsync(listId, await SharingSteps.AddMemberAsync(api, sender, nextOwner, listId));
                await nextOwner.AcceptOwnershipOfferValidAsync(listId);
                break;
            case "senderIsRemoved":
                await payer.RemoveSubscriptionMemberAsync(senderMemberId).SucceedAsync();
                break;
            case "senderLeaves":
                await sender.LeaveSubscriptionAsync().SucceedAsync();
                break;
            case "sharingOfTheListEnds":
                await sender.EndSharingAsync(listId).SucceedAsync();
                break;
            case "recipientIsRemovedFromTheList":
                await sender.RemoveMemberValidAsync(listId, await SharingSteps.AddMemberAsync(api, sender, recipient, listId));
                break;
            default:
                await recipient.LeaveSubscriptionAsync().SucceedAsync();
                await AddMemberAsync(payer, recipient);
                break;
        }

        Assert.Empty((await recipient.ReadSharedSubscriptionAsync()).Offers);
        await recipient.AcceptOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
        await recipient.DeclineOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
        Assert.False(await IsInListAsync(api, recipient, listId));
        Assert.Equal(endsForEveryRecipient ? 0 : 1, (await payer.ReadSharedSubscriptionAsync()).Offers.Count);
    }

    [Fact]
    public async Task Offer_RecipientJoinedByLink_IsNoLongerShown()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);

        await SharingSteps.AddMemberAsync(api, payer, member, listId);

        Assert.Empty((await member.ReadSharedSubscriptionAsync()).Offers);
        await member.AcceptOfferAsync(listId).SucceedAsync();
    }

    [Fact]
    public async Task Operations_RepeatedLate_ChangeNothing()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, accepting, declining) = await SignInGroupAsync(api);
        var listId = await CreateListAsync(api, payer);
        var (offeringId, acceptanceId, refusalId) = (Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid());
        var recipients = await payer.OfferListValidAsync(listId, offeringId);
        await accepting.AcceptOfferAsync(listId, acceptanceId).SucceedAsync();
        await declining.DeclineOfferAsync(listId, refusalId).SucceedAsync();
        await accepting.LeaveValidAsync(listId);

        Assert.Equal(recipients, await payer.OfferListValidAsync(listId, offeringId));
        await accepting.AcceptOfferAsync(listId, acceptanceId).SucceedAsync();

        Assert.False(await IsInListAsync(api, accepting, listId));
        Assert.Empty((await accepting.ReadSharedSubscriptionAsync()).Offers);
        Assert.True(Assert.Single((await declining.ReadSharedSubscriptionAsync()).Offers).IsDeclined);

        await payer.OfferListValidAsync(listId);
        await declining.DeclineOfferAsync(listId, refusalId).SucceedAsync();
        Assert.False(Assert.Single((await declining.ReadSharedSubscriptionAsync()).Offers).IsDeclined);
    }

    [Fact]
    public async Task Offer_RepeatedAfterTheNewOwnerOfferedTheList_NamesNobodyOfAnotherSharedSubscription()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var newOwner = await SignInPayerAsync(api);
        var otherMember = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(newOwner, otherMember);
        var listId = await CreateListAsync(api, payer);
        var operationId = Guid.NewGuid();
        Assert.Equal([member.DisplayName], await payer.OfferListValidAsync(listId, operationId));
        await payer.OfferOwnershipValidAsync(listId, await SharingSteps.AddMemberAsync(api, payer, newOwner, listId));
        await newOwner.AcceptOwnershipOfferValidAsync(listId);
        Assert.Equal([otherMember.DisplayName], await newOwner.OfferListValidAsync(listId));

        Assert.Equal([], await payer.OfferListValidAsync(listId, operationId));
    }

    [Fact]
    public async Task Operation_SameIdForAnotherOperation_ReturnsInvalidRequest()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        var (offeringId, refusalId) = (Guid.NewGuid(), Guid.NewGuid());
        await payer.OfferListValidAsync(listId, offeringId);
        await member.DeclineOfferAsync(listId, refusalId).SucceedAsync();
        await payer.OfferListValidAsync(listId);

        await payer
            .OfferListAsync(await CreateListAsync(api, payer), offeringId)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await member.AcceptOfferAsync(listId, refusalId).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        Assert.Equal(listId, Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers).ScopeId);
        Assert.False(await IsInListAsync(api, member, listId));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("operation")]
    [InlineData("0193f2c4-1111-7222-8333-444455556666")]
    public async Task Operations_WithoutValidOperationId_AreInvalid(string? operationId)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        var path = SharedSubscriptionRequests.GetOfferPath(listId);

        await payer.SendOperationAsync(HttpMethod.Put, path, operationId).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(0, await CountAsync<ScopeOffer>(api));

        await payer.OfferListValidAsync(listId);
        foreach (var answer in new[] { "accept", "decline" })
        {
            await member
                .SendOperationAsync(HttpMethod.Post, $"{path}/{answer}", operationId)
                .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        }

        Assert.False(Assert.Single((await member.ReadSharedSubscriptionAsync()).Offers).IsDeclined);
    }

    [Theory]
    [InlineData("offer", true)]
    [InlineData("offer", false)]
    [InlineData("accept", true)]
    [InlineData("accept", false)]
    [InlineData("decline", true)]
    [InlineData("decline", false)]
    public async Task Operation_AnswerOfTheCommitIsLost_RunsOnce(string operation, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            interceptor: commits
        );
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        if (operation != "offer")
        {
            await payer.OfferListValidAsync(listId);
        }

        var version = (await SharedScopeQueries.ReadScopeAsync(api, listId))!.Version;
        commits.CommitsUntilLoss = 1;

        await (
            operation switch
            {
                "offer" => payer.OfferListAsync(listId),
                "accept" => member.AcceptOfferAsync(listId),
                _ => member.DeclineOfferAsync(listId),
            }
        ).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        var offers = (await member.ReadSharedSubscriptionAsync()).Offers;
        Assert.Equal(operation == "accept" ? [] : [operation == "decline"], offers.Select(offer => offer.IsDeclined));
        Assert.Equal(operation == "accept", await IsInListAsync(api, member, listId));
        Assert.Equal(operation == "accept" ? version + 1 : version, (await SharedScopeQueries.ReadScopeAsync(api, listId))!.Version);
    }

    [Theory]
    [InlineData(false, 1)]
    [InlineData(false, 2)]
    [InlineData(true, 1)]
    [InlineData(true, 2)]
    public async Task State_PersonChangesTheSharedSubscriptionBetweenItsStatements_ShowsOnlyOffersOfTheNamedOne(bool isMember, int statementsBefore)
    {
        var read = new InterruptedRead("billing.shared_subscription");
        await using var api = await StartAsync(connectionString, interceptor: read);
        var person = await SyncTestDevice.SignInAsync(api);
        if (isMember)
        {
            var formerPayer = await SignInPayerAsync(api);
            await AddMemberAsync(formerPayer, person);
            await formerPayer.OfferListValidAsync(await CreateListAsync(api, formerPayer));
        }

        var payer = await SignInPayerAsync(api);
        var listId = await CreateListAsync(api, payer);
        read.Interruption = async () =>
        {
            if (isMember)
            {
                await person.LeaveSubscriptionAsync().SucceedAsync();
            }

            await AddMemberAsync(payer, person);
            await payer.OfferListValidAsync(listId);
        };
        read.StatementsUntilInterruption = statementsBefore;

        var state = await person.ReadSharedSubscriptionAsync();

        Assert.Equal(0, read.StatementsUntilInterruption);
        Assert.All(state.Offers, offer => Assert.Equal(state.PayerName, offer.SenderName));
        Assert.Equal(listId, Assert.Single((await person.ReadSharedSubscriptionAsync()).Offers).ScopeId);
    }

    [Theory]
    [InlineData("sync.scopes")]
    [InlineData("shopping.lists")]
    public async Task State_OfferedListIsDeletedBetweenItsStatements_OmitsTheOffer(string table)
    {
        var read = new InterruptedRead(table);
        await using var api = await StartAsync(connectionString, interceptor: read);
        var (payer, members) = await SignInSharedAsync(api, 1);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);
        read.Interruption = async () =>
            Assert.Null(Assert.Single((await payer.SyncShoppingAsync(payer.DeleteList(listId, api.TimeProvider.GetUtcNow()))).Results).Reason);
        read.StatementsUntilInterruption = 1;

        var state = await members[0].ReadSharedSubscriptionAsync();

        Assert.Equal(0, read.StatementsUntilInterruption);
        Assert.Empty(state.Offers);
    }

    [Fact]
    public async Task Cleanup_ExpiredOffer_IsRemovedAfterTheRetentionOfStoredResults()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, first, _) = await SignInGroupAsync(api);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);
        await first.DeclineOfferAsync(listId).SucceedAsync();

        api.TimeProvider.Advance(OfferLifetime + EndedOfferRetention);
        await RunCleanupAsync(api);
        Assert.Equal(2, await CountAsync<ScopeOffer>(api));

        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await RunCleanupAsync(api);
        Assert.Equal(0, await CountAsync<ScopeOffer>(api));
    }

    [Fact]
    public async Task Cleanup_OfferLockedTooLong_IsLeftToTheNextRun()
    {
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.010" }
        );
        var payer = await SignInPayerAsync(api);
        await AddMemberAsync(payer, await SyncTestDevice.SignInAsync(api));
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);
        api.TimeProvider.Advance(OfferLifetime + EndedOfferRetention + TimeSpan.FromMilliseconds(1));

        await using (await Administration.LockScopeOfferRowsAsync(listId))
        {
            await RunCleanupAsync(api);
        }

        Assert.Equal((0, 1), (await CountAsync<SharedSubscriptionJoin>(api), await CountAsync<ScopeOffer>(api)));
        await RunCleanupAsync(api);
        Assert.Equal(0, await CountAsync<ScopeOffer>(api));
    }

    private static async Task<(SyncTestDevice Payer, SyncTestDevice First, SyncTestDevice Second)> SignInGroupAsync(ApiHost api)
    {
        var (payer, members) = await SignInSharedAsync(api, 2);
        return (payer, members[0], members[1]);
    }
}
