using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionJoinTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly TimeSpan JoinLifetime = TimeSpan.FromDays(2);

    private static readonly TimeSpan EndedJoinRetention = TimeSpan.FromDays(46);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task RequestJoin_WithConsent_WaitsForThePayerWithoutAMembership()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);

        var state = await person.RequestJoinAsync(secret).ReadBodyAsync<SharedSubscriptionStateResponse>();

        Assert.Equal(("none", null, false), (state.Role, state.PayerName, state.MayInvite));
        var join = Assert.Single(state.Joins);
        Assert.Equal((payer.DisplayName, "waiting"), (join.PayerName, join.State));
        Assert.Equal(new SharedSubscriptionPreviewResponse(payer.DisplayName, "waiting"), await person.PreviewSubscriptionValidAsync(secret));
        Assert.Equal(
            new SharedSubscriptionWaitingJoinResponse(join.JoinId, person.DisplayName),
            Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Joins)
        );
        await payer.SetDisplayNameAsync("Renamed payer").SucceedAsync();
        Assert.Equal("Renamed payer", Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins).PayerName);
        Assert.Equal(1, await CountAsync<SharedSubscriptionMember>(api));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(null)]
    public async Task RequestJoin_WithoutConsent_CreatesNoJoin(bool? consent)
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);

        await person
            .RequestJoinAsync(new SharedSubscriptionJoinRequest(secret, consent), Guid.NewGuid().ToString())
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.ConsentMissing);

        Assert.Empty((await person.ReadSharedSubscriptionAsync()).Joins);
    }

    [Fact]
    public async Task RequestJoin_OfThePayer_ChangesNothing()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, _, secret) = await InviteAsync(api);

        var state = await payer.RequestJoinAsync(secret).ReadBodyAsync<SharedSubscriptionStateResponse>();

        Assert.Equal(("payer", true), (state.Role, state.MayInvite));
        Assert.Empty(state.Joins);
    }

    [Theory]
    [InlineData("expired")]
    [InlineData("revoked")]
    public async Task Join_InvitationEndedMeanwhile_StaysOpen(string cause)
    {
        await using var api = await StartAsync(connectionString, """{"SharedSubscriptionInvitationLifetime":"07:00:00"}""");
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var invitation = await payer.InviteToSubscriptionValidAsync();
        var join = await person.RequestJoinValidAsync(invitation.GetSecret());

        if (cause == "expired")
        {
            api.TimeProvider.Advance(TimeSpan.FromHours(7));
        }
        else
        {
            await payer.RevokeSubscriptionInvitationAsync(invitation.InvitationId).SucceedAsync();
        }

        Assert.Equal("waiting", (await person.PreviewSubscriptionValidAsync(invitation.GetSecret())).State);
        Assert.Equal(join, await person.RequestJoinValidAsync(invitation.GetSecret()));
        Assert.Equal(join.JoinId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Joins).JoinId);
    }

    [Theory]
    [InlineData("expired")]
    [InlineData("withdrawn")]
    public async Task Join_NoLongerOpen_IsNamedUntilTheRetentionEnds(string state)
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);
        var join = await person.RequestJoinValidAsync(secret);

        if (state == "expired")
        {
            api.TimeProvider.Advance(JoinLifetime - TimeSpan.FromMilliseconds(1));
            Assert.Equal(join, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
            api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        }
        else
        {
            await person.WithdrawJoinAsync(join.JoinId).SucceedAsync();
        }

        var ended = join with { State = state };
        Assert.Equal(ended, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
        Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Joins);
        Assert.Equal("none", (await person.PreviewSubscriptionValidAsync(secret)).State);
        await person.WithdrawJoinAsync(join.JoinId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);

        await RunCleanupAsync(api);
        Assert.Equal(ended, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
        api.TimeProvider.Advance(EndedJoinRetention);
        await RunCleanupAsync(api);
        Assert.Equal(ended, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await RunCleanupAsync(api);
        Assert.Empty((await person.ReadSharedSubscriptionAsync()).Joins);
    }

    [Fact]
    public async Task Cleanup_JoinLockedTooLong_LeavesOnlyItToTheNextRun()
    {
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.010" }
        );
        var (_, person, secret) = await InviteAsync(api);
        var locked = await person.RequestJoinValidAsync(secret);
        await (await SyncTestDevice.SignInAsync(api)).RequestJoinValidAsync(secret);
        var formerPerson = await SyncTestDevice.SignInAsync(api);
        await formerPerson.WithdrawJoinAsync((await formerPerson.RequestJoinValidAsync(secret)).JoinId).SucceedAsync();
        api.TimeProvider.Advance(EndedJoinRetention + TimeSpan.FromMilliseconds(1));

        await using (await Administration.LockSharedSubscriptionJoinRowAsync(locked.JoinId))
        {
            await RunCleanupAsync(api);
        }

        Assert.Equal([locked.JoinId], await ReadStoredWaitingJoinIdsAsync(api));
        Assert.Equal((0, 2), (await CountAsync<SharedSubscriptionInvitation>(api), await CountAsync<SharedSubscriptionJoin>(api)));
        await RunCleanupAsync(api);
        Assert.Empty(await ReadStoredWaitingJoinIdsAsync(api));
    }

    [Fact]
    public async Task RequestJoin_AfterTheLastJoinEnded_ReplacesIt()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);
        var withdrawn = await person.RequestJoinValidAsync(secret);
        await person.WithdrawJoinAsync(withdrawn.JoinId).SucceedAsync();

        var join = await person.RequestJoinValidAsync(secret);

        Assert.NotEqual(withdrawn.JoinId, join.JoinId);
        Assert.Equal("waiting", join.State);
        Assert.Equal(join.JoinId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Joins).JoinId);
    }

    [Fact]
    public async Task RequestJoin_OfTwoSharedSubscriptions_NamesBothNewestEndFirst()
    {
        await using var api = await StartAsync(connectionString);
        var (firstPayer, person, firstSecret) = await InviteAsync(api);
        var secondPayer = await SignInPayerAsync(api);
        var secondSecret = (await secondPayer.InviteToSubscriptionValidAsync()).GetSecret();
        await person.RequestJoinAsync(firstSecret).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        var state = await person.RequestJoinAsync(secondSecret).ReadBodyAsync<SharedSubscriptionStateResponse>();

        Assert.Equal(
            [(secondPayer.DisplayName, "waiting"), (firstPayer.DisplayName, "waiting")],
            state.Joins.Select(join => (join.PayerName, join.State))
        );
    }

    [Fact]
    public async Task WithdrawJoin_OfAnotherAccount_ChangesNothing()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);
        var join = await person.RequestJoinValidAsync(secret);

        await payer.WithdrawJoinAsync(join.JoinId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);

        Assert.Equal(join, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
    }

    [Fact]
    public async Task RequestJoin_RepeatedAfterTheWithdrawal_CreatesNoSecondJoin()
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);
        var (requestId, withdrawalId) = (Guid.NewGuid(), Guid.NewGuid());
        await person.RequestJoinAsync(secret, requestId).SucceedAsync();
        await person.RequestJoinAsync(secret, requestId).SucceedAsync();
        var join = Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins);
        await person.WithdrawJoinAsync(join.JoinId, withdrawalId).SucceedAsync();

        await person.WithdrawJoinAsync(join.JoinId, withdrawalId).SucceedAsync();
        await person.RequestJoinAsync(secret, requestId).SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromDays(7));
        await RunCleanupAsync(api);
        Assert.Equal(0, await CountAsync<SharedSubscriptionInvitation>(api));
        await person.RequestJoinAsync(secret, requestId).SucceedAsync();

        Assert.Equal(join with { State = "withdrawn" }, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
    }

    [Fact]
    public async Task RequestJoin_RejectedRequestRepeated_ReturnsTheFirstAnswer()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api, endDay: 2);
        var person = await SyncTestDevice.SignInAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(2) + RevenueCatSteps.RenewalTolerance);
        var operationId = Guid.NewGuid();
        await person.RequestJoinAsync(secret, operationId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        await RenewSubscriptionAsync(api, payer);

        await person.RequestJoinAsync(secret, operationId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);

        await person.RequestJoinAsync(secret).SucceedAsync();
    }

    [Fact]
    public async Task Operation_SameIdForTheOtherOperation_ReturnsInvalidRequest()
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);
        var (requestId, withdrawalId) = (Guid.NewGuid(), Guid.NewGuid());
        await person.RequestJoinAsync(secret, requestId).SucceedAsync();
        var join = Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins);

        await person.WithdrawJoinAsync(join.JoinId, requestId).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(join, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));

        await person.WithdrawJoinAsync(join.JoinId, withdrawalId).SucceedAsync();
        await person.RequestJoinAsync(secret, withdrawalId).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal("withdrawn", Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins).State);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("operation")]
    [InlineData("0193f2c4-1111-7222-8333-444455556666")]
    public async Task Operations_WithoutValidOperationId_AreInvalid(string? operationId)
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);

        await person
            .RequestJoinAsync(new SharedSubscriptionJoinRequest(secret, true), operationId)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Empty((await person.ReadSharedSubscriptionAsync()).Joins);

        var join = await person.RequestJoinValidAsync(secret);
        await person
            .SendOperationAsync(HttpMethod.Post, $"{SharedSubscriptionRequests.Path}/joins/{join.JoinId}/withdraw", operationId)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(join, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
    }

    [Theory]
    [InlineData("request", true)]
    [InlineData("request", false)]
    [InlineData("withdraw", true)]
    [InlineData("withdraw", false)]
    public async Task Operation_AnswerOfTheCommitIsLost_RunsOnce(string operation, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(commits))
        );
        var (payer, person, secret) = await InviteAsync(api);
        if (operation == "request")
        {
            commits.CommitsUntilLoss = 1;
        }

        var join = await person.RequestJoinValidAsync(secret);
        if (operation == "withdraw")
        {
            commits.CommitsUntilLoss = 1;
            await person.WithdrawJoinAsync(join.JoinId).SucceedAsync();
        }

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal(operation == "request" ? 1 : 0, (await payer.ReadSharedSubscriptionOverviewAsync()).Joins.Count);
        Assert.Equal(1, await CountAsync<SharedSubscriptionJoin>(api));
    }

    [Fact]
    public async Task RequestJoin_TwiceAtTheSameTime_CreatesOneJoin()
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);

        Task<SharedSubscriptionOwnJoinResponse>[] requests;
        await using (await Administration.LockSharedSubscriptionJoinsTableAsync())
        {
            requests = [person.RequestJoinValidAsync(secret), person.RequestJoinValidAsync(secret)];
            await Administration.WaitForLockWaitersAsync(2);
        }

        var joins = await Task.WhenAll(requests);

        Assert.Equal(joins[0], joins[1]);
    }

    [Fact]
    public async Task RequestJoin_WhileTheInvitationIsRevoked_CreatesNoJoin()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var invitation = await payer.InviteToSubscriptionValidAsync();

        Task<HttpResponseMessage> request;
        await using (await Administration.BeginUserDeletionMarkerAsync(person.AccountId))
        {
            request = person.RequestJoinAsync(invitation.GetSecret());
            await Administration.WaitForLockWaitersAsync(1);
            await payer.RevokeSubscriptionInvitationAsync(invitation.InvitationId).SucceedAsync();
        }

        await request.FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        Assert.Equal(0, await CountAsync<SharedSubscriptionJoin>(api));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task RequestJoin_WhileTheAccountIsDeleted_ReturnsAccountGone(bool isOnlyMarked)
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);

        var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(person.AccountId)
            : await Administration.BeginUserDeletionAsync(person.AccountId);
        var request = person.RequestJoinAsync(secret);
        await Administration.WaitForLockWaitersAsync(1);
        await deletion.CommitAsync();
        await deletion.DisposeAsync();

        await request.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(0, await CountAsync<SharedSubscriptionJoin>(api));
    }

    [Fact]
    public async Task RequestJoin_WhileThePayerIsDeleted_ReturnsInvitationNotFound()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);

        var deletion = await Administration.BeginUserDeletionAsync(payer.AccountId);
        var request = person.RequestJoinAsync(secret);
        await Administration.WaitForLockWaitersAsync(1);
        await deletion.CommitAsync();
        await deletion.DisposeAsync();

        await request.FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        Assert.Equal(0, await CountAsync<SharedSubscriptionJoin>(api));
    }

    [Fact]
    public async Task DeleteAccount_OfThePayer_ShowsWaitingJoinsAsExpired()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);
        var join = await person.RequestJoinValidAsync(secret);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(payer.AuthUserId));

        Assert.Equal(
            new SharedSubscriptionOwnJoinResponse(join.JoinId, null, "expired"),
            Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins)
        );
        await person.WithdrawJoinAsync(join.JoinId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.SharedSubscriptionJoinNotOpen);
        await SubscribeAsync(api, person);
        Assert.Empty((await person.ReadSharedSubscriptionOverviewAsync()).Joins);
    }

    [Fact]
    public async Task DeleteAccount_OfTheWaitingPerson_LeavesNoTrace()
    {
        await using var api = await StartAsync(connectionString);
        var (payer, person, secret) = await InviteAsync(api);
        await person.RequestJoinAsync(secret).SucceedAsync();
        api.AuthService.ResponseStatusCode = HttpStatusCode.InternalServerError;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(person.AuthUserId));
        await person.RequestJoinAsync(secret).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await person.WithdrawJoinAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);

        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(person.AuthUserId));

        Assert.Equal(0, await CountAsync<SharedSubscriptionJoin>(api));
        Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Joins);
        Assert.Equal(1, await CountAsync<SharedSubscriptionInvitation>(api));
    }

    [Fact]
    public async Task State_JoinWithAStateOfANewerVersion_IsReturnedAsStored()
    {
        await using var api = await StartAsync(connectionString);
        var (_, person, secret) = await InviteAsync(api);
        var join = await person.RequestJoinValidAsync(secret);
        await Administration.SetSharedSubscriptionJoinStateAsync(join.JoinId, "futureState");

        Assert.Equal(join with { State = "futureState" }, Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins));
    }

    private static Task<List<Guid>> ReadStoredWaitingJoinIdsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context
                .Set<SharedSubscriptionJoin>()
                .Where(join => join.State == SharedSubscriptionJoinState.Waiting)
                .Select(join => join.Id)
                .ToListAsync(TestContext.Current.CancellationToken)
        );

    private static async Task<(SyncTestDevice Payer, SyncTestDevice Person, string Secret)> InviteAsync(ApiHost api)
    {
        var payer = await SignInPayerAsync(api);
        return (payer, await SyncTestDevice.SignInAsync(api), (await payer.InviteToSubscriptionValidAsync()).GetSecret());
    }
}
