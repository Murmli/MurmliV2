using System.Net;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Sync;
using OpenTelemetry.Logs;
using static Murmli.Backend.Api.Tests.Infrastructure.AccountStatusSteps;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionDissolutionTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly DateTimeOffset PeriodEnd = RevenueCatSteps.Start.AddDays(30);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private static CancellationToken CancellationToken => TestContext.Current.CancellationToken;

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task Leave_OfThePayer_EndsEverythingButTheListsAndRewritesTheStatusOfTheMembers()
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var waiting = await SyncTestDevice.SignInAsync(api);
        var join = await waiting.RequestJoinValidAsync(secret);
        var members = new[] { await SignInWithoutCreditsAsync(api), await SignInWithoutCreditsAsync(api) };
        foreach (var member in members)
        {
            await AddMemberAsync(payer, member, secret);
        }

        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, members[0], listId);
        await payer.OfferListValidAsync(listId);
        await HandleChangesAsync(api);
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await payer.LeaveSubscriptionAsync().SucceedAsync();
        await HandleChangesAsync(api);

        foreach (var member in members)
        {
            var former = await member.ReadSharedSubscriptionAsync();
            Assert.Equal(("none", null, 0), (former.Role, former.PayerName, former.Joins.Count));
            Assert.Equal(("none", false), await ReadStoredReasonAsync(api, member.AccountId));
        }

        Assert.Equal(
            members.Select(member => member.AccountId).Order(),
            (await recorder.ReadCommittedAsync(_ => true)).SelectMany(notification => notification.AccountIds).Order()
        );
        Assert.Equal(
            new SharedSubscriptionOwnJoinResponse(join.JoinId, null, "expired"),
            Assert.Single((await waiting.ReadSharedSubscriptionAsync()).Joins)
        );
        await waiting.PreviewSubscriptionAsync(secret).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        await members[1].AcceptOfferAsync(listId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
        await payer.LeaveSubscriptionAsync().FailAsync(HttpStatusCode.Conflict, TestProblemTypes.NotInSharedSubscription);
        var payerState = await payer.ReadSharedSubscriptionAsync();
        Assert.Equal(("none", null, true), (payerState.Role, payerState.PayerName, payerState.MayInvite));
        Assert.Equal(
            (0, 0, 0, 0),
            (
                await CountAsync<SharedSubscription>(api),
                await CountAsync<SharedSubscriptionMember>(api),
                await CountAsync<SharedSubscriptionInvitation>(api),
                await CountAsync<ScopeOffer>(api)
            )
        );
        Assert.Equal(
            new Guid?[] { payer.AccountId, members[0].AccountId },
            (await SharedScopeQueries.ReadMemberEntriesAsync(api, listId))
                .Where(entry => entry.State == SyncMemberState.Active)
                .Select(entry => entry.AccountId)
        );
    }

    [Theory]
    [InlineData("payerIsDeleted", "AccountDeleted")]
    [InlineData("subscriptionEnds", "SubscriptionEnded")]
    [InlineData("refund", "SubscriptionEnded")]
    [InlineData("transfer", "SubscriptionEnded")]
    public async Task Dissolution_WithoutTheConsentOfThePayer_RewritesTheStatusOfTheMembersOnceAndKeepsTheirLists(string cause, string expectedReason)
    {
        var logRecords = new List<LogRecord>();
        SyncTestDevice[] members;
        await using (var api = await StartWithAccountStatusAsync(connectionString, logRecords))
        {
            var payer = await SignInPayerAsync(api);
            var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
            var waiting = await SyncTestDevice.SignInAsync(api);
            var join = await waiting.RequestJoinValidAsync(secret);
            members = [await SignInWithoutCreditsAsync(api), await SignInWithoutCreditsAsync(api)];
            foreach (var member in members)
            {
                await AddMemberAsync(payer, member, secret);
            }

            var listId = await CreateListAsync(api, members[0]);
            await SharingSteps.AddMemberAsync(api, members[0], members[1], listId);
            var offeredListId = await CreateListAsync(api, members[0]);
            await members[0].OfferListAsync(offeredListId).SucceedAsync();
            await HandleChangesAsync(api);
            await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

            await EndAsync(api, payer, cause);
            await HandleChangesAsync(api);

            foreach (var member in members)
            {
                Assert.Equal(("none", false), await ReadStoredReasonAsync(api, member.AccountId));
                Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
                Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(member.AccountId)));
            }

            Assert.Equal(
                new SharedSubscriptionOwnJoinResponse(join.JoinId, null, "expired"),
                Assert.Single((await waiting.ReadSharedSubscriptionAsync()).Joins)
            );
            await waiting.RequestJoinAsync(secret).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
            Assert.Equal(
                (0, 0, 0),
                (
                    await CountAsync<SharedSubscription>(api),
                    await CountAsync<SharedSubscriptionInvitation>(api),
                    await CountAsync<ScopeOffer>(api)
                )
            );
            await members[1]
                .AcceptOfferAsync(offeredListId)
                .FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionOfferNotOpen);
            Assert.Equal(
                [SyncMemberState.Active, SyncMemberState.Active],
                (await SharedScopeQueries.ReadMemberEntriesAsync(api, listId)).Select(entry => entry.State)
            );
        }

        var dissolved = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SharedSubscriptionDissolved");
        Assert.Contains($"Reason={expectedReason}", TestTelemetry.Describe(dissolved));
    }

    [Fact]
    public async Task Subscription_CancelledOrShortlyWithoutAccessAroundTheRenewal_DissolvesNothing()
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        await AddMemberAsync(payer, member);
        var cancelled = RevenueCatSteps.CreateSubscription($"sub-{payer.AccountId}", 0, 30);
        cancelled["auto_renewal_status"] = "will_not_renew";
        api.RevenueCat.SetSubscriptions(payer.AccountId, cancelled);
        await RevenueCatSteps.RefreshAsync(api, payer.AuthUserId);
        await HandleChangesAsync(api);
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);

        api.TimeProvider.SetUtcNow(PeriodEnd + RevenueCatSteps.RenewalTolerance / 2);
        api.RevenueCat.SetSubscriptions(payer.AccountId);
        await RevenueCatSteps.RefreshAsync(api, payer.AuthUserId);
        await HandleChangesAsync(api);

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.Equal(("subscription", false), await ReadStoredReasonAsync(api, member.AccountId));

        api.TimeProvider.SetUtcNow(PeriodEnd + RevenueCatSteps.RenewalTolerance);
        await RevenueCatSteps.RunAsync(api);
        await HandleChangesAsync(api);

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    // RevenueCat can go on reporting access after the end of the period, so the stored state stays the same
    [Fact]
    public async Task Subscription_EndsByTimeOnly_TakesTheRightsAtOnceAndIsDissolvedByTheReconciliation()
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        await AddMemberAsync(payer, member);
        await HandleChangesAsync(api);
        api.TimeProvider.SetUtcNow(PeriodEnd + RevenueCatSteps.RenewalTolerance);

        var response = await member.SyncAsync(
            [.. DataTypes, SyncTestDevice.ShoppingListDataType],
            [member.CreateList(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "list")]
        );
        Assert.Equal("accountMayNotWrite", Assert.Single(response.Results).Reason);
        Assert.Equal(("none", false), await ReadStoredReasonAsync(api, member.AccountId));
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);

        await RevenueCatSteps.RunAsync(api);
        await HandleChangesAsync(api);

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Fact]
    public async Task Subscription_RenewedAfterRevenueCatWasUnreachable_KeepsTheMembersAndRewritesTheirStatus()
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        await AddMemberAsync(payer, member);
        await HandleChangesAsync(api);
        api.TimeProvider.SetUtcNow(PeriodEnd.AddDays(2));
        await member.SyncAsync(DataTypes, []);
        // Any booking of the payer marks it too, but says nothing about its subscription
        await CreditSteps.GrantAsync(api, payer.AccountId, "grant", 1);
        await HandleChangesAsync(api);
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.Equal(("credits", false), await ReadStoredReasonAsync(api, member.AccountId));

        api.RevenueCat.SetSubscriptions(payer.AccountId, RevenueCatSteps.CreateSubscription($"sub-{payer.AccountId}", 30, 60));
        await RevenueCatSteps.RunAsync(api);
        await HandleChangesAsync(api);

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.Equal(("subscription", false), await ReadStoredReasonAsync(api, member.AccountId));
    }

    [Fact]
    public async Task Dissolution_StatusOfOneMemberFails_RewritesTheOthersAndCatchesUp()
    {
        await using var api = await StartWithAccountStatusAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var failing = await SignInWithoutCreditsAsync(api);
        var other = await SignInWithoutCreditsAsync(api);
        await AddMemberAsync(payer, failing, secret);
        await AddMemberAsync(payer, other, secret);
        await HandleChangesAsync(api);
        await Administration.FailWritesAsync("accounts.statuses", "UPDATE", $"NEW.id = '{failing.PersonalScopeId}'", "22000");

        await payer.LeaveSubscriptionAsync().SucceedAsync();
        await api.WaitUntilAsync(async () => await CountOpenChangesAsync(api) == 1);

        Assert.Equal(("none", false), await ReadStoredReasonAsync(api, other.AccountId));
        Assert.Equal(("subscription", false), await ReadStoredReasonAsync(api, failing.AccountId));

        await Administration.StopFailingWritesAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await HandleChangesAsync(api);
        Assert.Equal(("none", false), await ReadStoredReasonAsync(api, failing.AccountId));
    }

    [Fact]
    public async Task Dissolution_InterruptedBeforeItCommits_IsFinishedByALaterTurn()
    {
        var logRecords = new List<LogRecord>();
        await using var api = await StartWithAccountStatusAsync(connectionString, logRecords);
        var payer = await SignInPayerAsync(api);
        var member = await SignInWithoutCreditsAsync(api);
        await AddMemberAsync(payer, member);
        await HandleChangesAsync(api);
        await Administration.FailWritesAsync("billing.shared_subscriptions", "DELETE", "true", "22000");

        await EndSubscriptionAsync(api, payer);
        await api.WaitUntilAsync(() => Task.FromResult(logRecords.ToArray().Any(logRecord => logRecord.EventId.Name == "AccountStatusInterrupted")));

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        await Administration.StopFailingWritesAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await HandleChangesAsync(api);

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.Equal(("none", false), await ReadStoredReasonAsync(api, member.AccountId));
    }

    [Theory]
    [InlineData("payer")]
    [InlineData("member")]
    [InlineData("waiting")]
    public async Task DeleteAccount_RevenueCatFails_HasAlreadyEndedItsPart(string role)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member, secret);
        var waiting = await SyncTestDevice.SignInAsync(api);
        var join = await waiting.RequestJoinValidAsync(secret);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListAsync(listId).SucceedAsync();
        await member.OfferListAsync(await CreateListAsync(api, member)).SucceedAsync();
        var deleted = role switch
        {
            "payer" => payer,
            "member" => member,
            _ => waiting,
        };
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.Locked);

        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(deleted.AuthUserId));

        await AssertNoTraceAsync(api, deleted.AccountId);
        await deleted.LeaveSubscriptionAsync().FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await deleted.RequestJoinAsync(secret).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await deleted.WithdrawJoinAsync(join.JoinId).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await deleted.OfferListAsync(listId).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await deleted.AcceptOfferAsync(listId).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await deleted.DeclineOfferAsync(listId).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(role == "waiting" ? 2 : 0, await CountAsync<ScopeOffer>(api));
        if (role == "waiting")
        {
            await payer.ApproveJoinAsync(join.JoinId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);
        }

        api.RevenueCat.Failure = null;
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(deleted.AuthUserId));
        await AssertNoTraceAsync(api, deleted.AccountId);
        Assert.Equal(role == "payer" ? 0 : 1, await CountAsync<SharedSubscriptionInvitation>(api));
    }

    [Fact]
    public async Task DeleteAccount_ListsCannotBeDeletedYet_HasAlreadyEndedItsJoin()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var waiting = await SyncTestDevice.SignInAsync(api);
        await waiting.RequestJoinAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret()).SucceedAsync();
        await Administration.FailWritesAsync("sync.scopes", "DELETE", "true", "22000");

        Assert.Equal(HttpStatusCode.InternalServerError, await api.DeleteMeAsync(waiting.AuthUserId));

        Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Joins);
        await Administration.StopFailingWritesAsync();
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(waiting.AuthUserId));
    }

    [Fact]
    public async Task Leave_OfThePayerRepeatedAfterANewInvitation_KeepsTheNewSharedSubscription()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        await payer.InviteToSubscriptionValidAsync();
        var operationId = Guid.NewGuid();
        await payer.LeaveSubscriptionAsync(operationId).SucceedAsync();
        await payer.InviteToSubscriptionValidAsync();

        await payer.LeaveSubscriptionAsync(operationId).SucceedAsync();

        Assert.Equal("payer", (await payer.ReadSharedSubscriptionAsync()).Role);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Leave_OfThePayerWhoseCommitAnswerIsLost_DissolvesOnce(bool reachesDatabase)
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
        commits.CommitsUntilLoss = 1;

        await payer.LeaveSubscriptionAsync().SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal(("none", "none"), ((await payer.ReadSharedSubscriptionAsync()).Role, (await member.ReadSharedSubscriptionAsync()).Role));
    }

    private static async Task EndAsync(ApiHost api, SyncTestDevice payer, string cause)
    {
        switch (cause)
        {
            case "payerIsDeleted":
                Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(payer.AuthUserId));
                break;
            case "subscriptionEnds":
                api.TimeProvider.SetUtcNow(PeriodEnd);
                await EndSubscriptionAsync(api, payer);
                break;
            case "refund":
                await EndSubscriptionAsync(api, payer);
                break;
            default:
                api.RevenueCat.SetSubscriptions(payer.AccountId);
                await RevenueCatSteps.RefreshAsync(api, payer.AuthUserId);
                break;
        }
    }

    private static async Task AssertNoTraceAsync(ApiHost api, Guid accountId) =>
        Assert.Equal(
            (0, 0, 0),
            await api.QueryDatabaseAsync(async context =>
                (
                    await context.Set<SharedSubscription>().CountAsync(shared => shared.PayerAccountId == accountId, CancellationToken),
                    await context.Set<SharedSubscriptionMember>().CountAsync(member => member.AccountId == accountId, CancellationToken),
                    await context.Set<SharedSubscriptionJoin>().CountAsync(join => join.AccountId == accountId, CancellationToken)
                )
            )
        );
}
