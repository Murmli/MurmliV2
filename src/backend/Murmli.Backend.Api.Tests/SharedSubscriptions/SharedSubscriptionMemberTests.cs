using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionMemberTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData("remove")]
    [InlineData("leave")]
    public async Task Membership_Ended_LeavesTheOtherMembersAndLetsThePersonJoinAgain(string operation)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var (member, other) = (await SyncTestDevice.SignInAsync(api), await SyncTestDevice.SignInAsync(api));
        var memberId = await AddMemberAsync(payer, member, secret);
        var otherId = await AddMemberAsync(payer, other, secret);

        await EndMembershipAsync(operation, payer, member, memberId).SucceedAsync();

        var former = await member.ReadSharedSubscriptionAsync();
        Assert.Equal(("none", null, 0), (former.Role, former.PayerName, former.Joins.Count));
        Assert.Equal(otherId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Members).MemberId);
        Assert.Equal("member", (await other.ReadSharedSubscriptionAsync()).Role);
        await payer.RemoveSubscriptionMemberAsync(memberId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound);
        await member.LeaveSubscriptionAsync().FailAsync(HttpStatusCode.Conflict, TestProblemTypes.NotInSharedSubscription);
        Assert.NotEqual(memberId, await AddMemberAsync(payer, member, secret));
    }

    [Fact]
    public async Task RemoveMember_NotByThePayerOfTheMember_IsRejected()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member, secret);
        var memberWithOwnSubscription = await SignInPayerAsync(api);
        await AddMemberAsync(payer, memberWithOwnSubscription, secret);
        var otherPayer = await SignInPayerAsync(api);
        await otherPayer.InviteToSubscriptionValidAsync();

        foreach (var device in new[] { member, memberWithOwnSubscription, await SyncTestDevice.SignInAsync(api) })
        {
            await device
                .RemoveSubscriptionMemberAsync(memberId)
                .FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        }

        await otherPayer.RemoveSubscriptionMemberAsync(memberId).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound);

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Fact]
    public async Task RemoveMember_FromLists_EndsOnlyMembershipsInListsOfThePayer()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var (member, other) = (await SyncTestDevice.SignInAsync(api), await SyncTestDevice.SignInAsync(api));
        var memberId = await AddMemberAsync(payer, member, secret);
        var otherId = await AddMemberAsync(payer, other, secret);
        var listIds = new[] { await CreateListAsync(api, payer), await CreateListAsync(api, payer) };
        foreach (var listId in listIds)
        {
            await SharingSteps.AddMemberAsync(api, payer, member, listId);
            await SharingSteps.AddMemberAsync(api, payer, other, listId);
        }

        var foreignListId = await CreateListAsync(api, other);
        await SharingSteps.AddMemberAsync(api, other, member, foreignListId);
        var ownListId = await CreateListAsync(api, member);
        await SharingSteps.AddMemberAsync(api, member, payer, ownListId);

        await payer.RemoveSubscriptionMemberAsync(memberId, removesFromLists: true).SucceedAsync();

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.Equal(otherId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Members).MemberId);
        foreach (var listId in listIds)
        {
            Assert.False(await IsInListAsync(api, member, listId));
            Assert.True(await IsInListAsync(api, other, listId));
        }

        Assert.True(await IsInListAsync(api, member, foreignListId));
        Assert.True(await IsInListAsync(api, member, ownListId));
        Assert.True(await IsInListAsync(api, payer, ownListId));
    }

    [Fact]
    public async Task RemoveMember_WithoutTheChoiceForLists_LeavesTheListsAlone()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);

        await payer.RemoveSubscriptionMemberAsync(memberId).SucceedAsync();

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.True(await IsInListAsync(api, member, listId));
    }

    [Fact]
    public async Task RemoveMember_FromListsNotByThePayerOfTheMember_LeavesTheListsAlone()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member, secret);
        var memberWithOwnSubscription = await SignInPayerAsync(api);
        await AddMemberAsync(payer, memberWithOwnSubscription, secret);
        var otherPayer = await SignInPayerAsync(api);
        await otherPayer.InviteToSubscriptionValidAsync();

        foreach (
            var (device, statusCode, problemType) in new[]
            {
                (memberWithOwnSubscription, HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer),
                (otherPayer, HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound),
            }
        )
        {
            var listId = await CreateListAsync(api, device);
            await SharingSteps.AddMemberAsync(api, device, member, listId);

            await device.RemoveSubscriptionMemberAsync(memberId, removesFromLists: true).FailAsync(statusCode, problemType);

            Assert.True(await IsInListAsync(api, member, listId));
        }

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Fact]
    public async Task RemoveMember_InterruptedBetweenTheLists_IsFinishedByTheRepetition()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member);
        var listIds = new[] { await CreateListAsync(api, payer), await CreateListAsync(api, payer) };
        foreach (var listId in listIds)
        {
            await SharingSteps.AddMemberAsync(api, payer, member, listId);
        }

        var operationId = Guid.NewGuid();
        await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(listIds[1]))
        {
            await payer
                .RemoveSubscriptionMemberAsync(memberId, operationId, removesFromLists: true)
                .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.True(await IsInListAsync(api, member, listIds[1]));

        await payer.RemoveSubscriptionMemberAsync(memberId, operationId, removesFromLists: true).SucceedAsync();

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.False(await IsInListAsync(api, member, listIds[0]));
        Assert.False(await IsInListAsync(api, member, listIds[1]));
    }

    [Theory]
    [InlineData("subscriptionEnded")]
    [InlineData("productNotShareable")]
    public async Task PayerOperations_WithoutAnActiveShareableSubscription_AreRejectedExceptLeaving(string cause)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api, endDay: 1);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member, secret);
        var waiting = await SyncTestDevice.SignInAsync(api);
        var join = await waiting.RequestJoinValidAsync(secret);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);

        if (cause == "subscriptionEnded")
        {
            api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(1) + RevenueCatSteps.RenewalTolerance);
        }
        else
        {
            await SubscribeAsync(api, payer, endDay: 1, productId: "prodWithoutSetting");
        }

        await payer.GetSharedSubscriptionOverviewAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        await payer.ApproveJoinAsync(join.JoinId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        await payer.DeclineJoinAsync(join.JoinId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        await payer.RemoveSubscriptionMemberAsync(memberId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        await payer
            .RemoveSubscriptionMemberAsync(memberId, removesFromLists: true)
            .FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.True(await IsInListAsync(api, member, listId));
        Assert.Equal(join, Assert.Single((await waiting.ReadSharedSubscriptionAsync()).Joins));

        await payer.LeaveSubscriptionAsync().SucceedAsync();

        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Theory]
    [InlineData("remove")]
    [InlineData("leave")]
    public async Task Operation_RepeatedAfterThePersonJoinedAgain_ChangesNothing(string operation)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member, secret);
        var operationId = Guid.NewGuid();
        await EndMembershipAsync(operation, payer, member, memberId, operationId).SucceedAsync();
        var newMemberId = await AddMemberAsync(payer, member, secret);

        await EndMembershipAsync(operation, payer, member, memberId, operationId).SucceedAsync();

        Assert.Equal(newMemberId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Members).MemberId);
        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Fact]
    public async Task RemoveMember_FromListsRepeatedAfterThePersonJoinedAgain_ChangesNothing()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member, secret);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);
        var operationId = Guid.NewGuid();
        await payer.RemoveSubscriptionMemberAsync(memberId, operationId, removesFromLists: true).SucceedAsync();
        await AddMemberAsync(payer, member, secret);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);

        await payer.RemoveSubscriptionMemberAsync(memberId, operationId, removesFromLists: true).SucceedAsync();

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.True(await IsInListAsync(api, member, listId));
    }

    [Fact]
    public async Task Operation_SameIdForAnotherOperation_ReturnsInvalidRequest()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member, secret);
        var operationId = Guid.NewGuid();
        await payer.RemoveSubscriptionMemberAsync(memberId, operationId).SucceedAsync();
        var newMemberId = await AddMemberAsync(payer, member, secret);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);

        await payer.RemoveSubscriptionMemberAsync(newMemberId, operationId).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await payer
            .RemoveSubscriptionMemberAsync(newMemberId, operationId, removesFromLists: true)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await payer.LeaveSubscriptionAsync(operationId).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        Assert.Equal(newMemberId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Members).MemberId);
        Assert.True(await IsInListAsync(api, member, listId));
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
        var memberId = await AddMemberAsync(payer, member);

        await payer
            .SendOperationAsync(HttpMethod.Delete, $"{SharedSubscriptionRequests.Path}/members/{memberId}", operationId)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await member
            .SendOperationAsync(HttpMethod.Post, $"{SharedSubscriptionRequests.Path}/leave", operationId)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);

        Assert.Equal("member", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    [Theory]
    [InlineData("remove", true)]
    [InlineData("remove", false)]
    [InlineData("leave", true)]
    [InlineData("leave", false)]
    public async Task Operation_AnswerOfTheCommitIsLost_RunsOnce(string operation, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(commits))
        );
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member);
        commits.CommitsUntilLoss = 1;

        await EndMembershipAsync(operation, payer, member, memberId).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Members);
        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
    }

    // The commits of the removal: the offers of the person, the list, the membership
    [Theory]
    [InlineData(1, true)]
    [InlineData(1, false)]
    [InlineData(2, true)]
    [InlineData(2, false)]
    [InlineData(3, true)]
    [InlineData(3, false)]
    public async Task RemoveMember_FromListsAnswerOfACommitIsLost_RunsOnce(int lostCommit, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(commits))
        );
        var payer = await SignInPayerAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await AddMemberAsync(payer, member);
        var listId = await CreateListAsync(api, payer);
        await SharingSteps.AddMemberAsync(api, payer, member, listId);
        commits.CommitsUntilLoss = lostCommit;

        await payer.RemoveSubscriptionMemberAsync(memberId, removesFromLists: true).SucceedAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal("none", (await member.ReadSharedSubscriptionAsync()).Role);
        Assert.False(await IsInListAsync(api, member, listId));
    }

    private static Task<HttpResponseMessage> EndMembershipAsync(
        string operation,
        SyncTestDevice payer,
        SyncTestDevice member,
        Guid memberId,
        Guid? operationId = null
    ) => operation == "remove" ? payer.RemoveSubscriptionMemberAsync(memberId, operationId) : member.LeaveSubscriptionAsync(operationId);
}
