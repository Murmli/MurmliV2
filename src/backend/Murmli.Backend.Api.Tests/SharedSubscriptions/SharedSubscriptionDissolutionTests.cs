using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Sync;
using static Murmli.Backend.Api.Tests.Infrastructure.AccountStatusSteps;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionDissolutionTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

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
        await payer.LeaveSubscriptionAsync().FailAsync(HttpStatusCode.Conflict, TestProblemTypes.NotInSharedSubscription);
        var payerState = await payer.ReadSharedSubscriptionAsync();
        Assert.Equal(("none", null, true), (payerState.Role, payerState.PayerName, payerState.MayInvite));
        Assert.Equal(
            (0, 0, 0),
            (
                await CountAsync<SharedSubscription>(api),
                await CountAsync<SharedSubscriptionMember>(api),
                await CountAsync<SharedSubscriptionInvitation>(api)
            )
        );
        Assert.All(await SharedScopeQueries.ReadMemberEntriesAsync(api, listId), entry => Assert.Equal(SyncMemberState.Active, entry.State));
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
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(commits))
        );
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await AddMemberAsync(payer, member);
        commits.CommitsUntilLoss = 1;

        await payer.LeaveSubscriptionAsync().SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal(("none", "none"), ((await payer.ReadSharedSubscriptionAsync()).Role, (await member.ReadSharedSubscriptionAsync()).Role));
    }
}
