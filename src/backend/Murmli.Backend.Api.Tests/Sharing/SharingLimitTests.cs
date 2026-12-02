using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Sharing;

public class SharingLimitTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    [Fact]
    public async Task ListAndRevokeInvitations_ShareOneMinuteWindow_Returns429WithRetryAfter()
    {
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sharing:RateLimits:OperationsPerMinute"] = "2" },
            testDataTypes: true
        );
        var windowStart = Stopwatch.GetTimestamp();
        var owner = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board"));
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        using (var listed = await owner.ListInvitationsAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.OK, listed.StatusCode);
        }

        using (var revoked = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
        }

        using var listedAgain = await owner.ListInvitationsAsync(boardId);
        using var revokedAgain = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId);

        foreach (var rejected in new[] { listedAgain, revokedAgain })
        {
            await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
            // The window of a new partition starts at its first request, which comes after windowStart
            Assert.InRange(
                Assert.NotNull(rejected.Headers.RetryAfter?.Delta),
                TimeSpan.FromMinutes(1) - Stopwatch.GetElapsedTime(windowStart),
                TimeSpan.FromMinutes(1)
            );
        }

        await owner.CreateValidInvitationAsync(boardId);
    }

    [Fact]
    public async Task CreateInvitation_AboveHourlyLimit_Returns429WithRetryAfter()
    {
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sharing:RateLimits:InvitationsPerHour"] = "2" },
            testDataTypes: true
        );
        var windowStart = Stopwatch.GetTimestamp();
        var owner = await SyncTestDevice.SignInAsync(api);
        var otherOwner = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        var otherBoardId = Guid.NewGuid();
        var now = api.TimeProvider.GetUtcNow();
        await owner.ApplyAllAsync(owner.CreateBoard(boardId, now, "board"));
        await otherOwner.ApplyAllAsync(otherOwner.CreateBoard(otherBoardId, now, "board"));
        await owner.CreateValidInvitationAsync(boardId);
        await owner.CreateValidInvitationAsync(boardId);

        using var rejected = await owner.CreateInvitationAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        // The window of a new partition starts at its first request, which comes after windowStart
        Assert.InRange(
            Assert.NotNull(rejected.Headers.RetryAfter?.Delta),
            TimeSpan.FromHours(1) - Stopwatch.GetElapsedTime(windowStart),
            TimeSpan.FromHours(1)
        );
        Assert.Equal(2, (await SharedScopeQueries.ReadInvitationsAsync(api, boardId)).Count);
        using (var listed = await owner.ListInvitationsAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.OK, listed.StatusCode);
        }

        await otherOwner.CreateValidInvitationAsync(otherBoardId);
    }

    [Fact]
    public async Task Join_ScopeFull_RejectsScopeFull()
    {
        await using var api = await StartApiAsync("Sync:DataTypes:testBoard:MaxMembersPerScope", "2");
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var member = await SyncTestDevice.SignInAsync(api);
        var latecomer = await SyncTestDevice.SignInAsync(api);
        await member.JoinValidAsync(invitation.GetSecret());
        var scope = await SharedScopeQueries.ReadScopeAsync(api, boardId);

        using var rejected = await latecomer.JoinAsync(invitation.GetSecret());

        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.ScopeFull);
        Assert.Equal(
            new Guid?[] { owner.AccountId, member.AccountId }.Order(),
            (await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Select(entry => entry.AccountId).Order()
        );
        Assert.Equal(scope?.Version, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version);
    }

    [Fact]
    public async Task Join_ForeignLimitReached_RejectsMembershipLimitReached()
    {
        await using var api = await StartApiAsync("Sync:Membership:MaxForeignScopesPerAccount", "1");
        var (firstOwner, firstBoardId) = await SharingSteps.CreateBoardAsync(api);
        var (secondOwner, secondBoardId) = await SharingSteps.CreateBoardAsync(api);
        var joiner = await SyncTestDevice.SignInAsync(api);
        await joiner.ApplyAllAsync(joiner.CreateBoard(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "own board"));
        await SharingSteps.AddMemberAsync(api, firstOwner, joiner, firstBoardId);
        var invitation = await secondOwner.CreateValidInvitationAsync(secondBoardId);

        using var rejected = await joiner.JoinAsync(invitation.GetSecret());

        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.MembershipLimitReached);
        Assert.Equal(secondOwner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, secondBoardId)).AccountId);
    }

    [Fact]
    public async Task Join_OwnerWithOpenOfferAtForeignLimit_RejectsMembershipLimitReached()
    {
        await using var api = await StartApiAsync("Sync:Membership:MaxForeignScopesPerAccount", "1");
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var (otherOwner, otherBoardId) = await SharingSteps.CreateBoardAsync(api);
        var recipientId = await SharingSteps.AddMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        var secret = (await otherOwner.CreateValidInvitationAsync(otherBoardId)).GetSecret();
        await owner.OfferOwnershipValidAsync(boardId, recipientId);

        using var rejected = await owner.JoinAsync(secret);

        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.MembershipLimitReached);
        Assert.Equal(otherOwner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, otherBoardId)).AccountId);
        using (var withdrawn = await owner.WithdrawOwnershipOfferAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.NoContent, withdrawn.StatusCode);
        }

        Assert.Equal(otherBoardId, await owner.JoinValidAsync(secret));
    }

    [Fact]
    public async Task Offer_OwnerAtForeignLimit_RejectsMembershipLimitReached()
    {
        await using var api = await StartApiAsync("Sync:Membership:MaxForeignScopesPerAccount", "1");
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var (otherOwner, otherBoardId) = await SharingSteps.CreateBoardAsync(api);
        var recipientId = await SharingSteps.AddMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        await SharingSteps.AddMemberAsync(api, otherOwner, owner, otherBoardId);
        var scope = await SharedScopeQueries.ReadScopeAsync(api, boardId);

        using var rejected = await owner.OfferOwnershipAsync(boardId, recipientId);

        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.MembershipLimitReached);
        Assert.Equal(scope?.Version, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version);
        Assert.All(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => Assert.Null(entry.OwnershipOfferedAt));
    }

    [Fact]
    public async Task Offer_ReplacingOpenOfferAtForeignLimit_ReplacesOffer()
    {
        await using var api = await StartApiAsync("Sync:Membership:MaxForeignScopesPerAccount", "1");
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var firstRecipientId = await SharingSteps.AddMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        var secondRecipientId = await SharingSteps.AddMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        await owner.OfferOwnershipValidAsync(boardId, firstRecipientId);

        await owner.OfferOwnershipValidAsync(boardId, secondRecipientId);

        Assert.Equal(
            secondRecipientId,
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.OwnershipOfferedAt is not null).Id
        );
    }

    [Fact]
    public async Task Accept_ConcurrentWithRootCreateAtOwnedLimit_KeepsOwnedLimit()
    {
        var connectionString = postgres.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:DataTypes:testBoard:MaxOwnedScopesPerAccount"] = "1" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var recipient = await SyncTestDevice.SignInAsync(api);
        var recipientId = await SharingSteps.AddMemberAsync(api, owner, recipient, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> accept;
        Task<SyncResponse> rootCreate;
        await using (await administration.LockScopeRowAsync(recipient.PersonalScopeId))
        {
            accept = recipient.AcceptOwnershipOfferAsync(boardId);
            rootCreate = recipient.SyncAllAsync(recipient.CreateBoard(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "own board"));
            await administration.WaitForLockWaitersAsync(2);
        }

        using var acceptResponse = await accept;
        var createResult = Assert.Single((await rootCreate).Results);

        if (acceptResponse.StatusCode == HttpStatusCode.NoContent)
        {
            Assert.Equal(("rejected", "limitExceeded"), (createResult.Status, createResult.Reason));
        }
        else
        {
            await SyncTestDevice.AssertProblemAsync(acceptResponse, HttpStatusCode.Conflict, TestProblemTypes.OwnedScopeLimitReached);
            Assert.Equal("applied", createResult.Status);
        }

        Assert.Equal(1, await SharedScopeQueries.CountOwnedScopesAsync(api, recipient.AccountId, TestBoardType.ScopeKindName));
    }

    [Fact]
    public async Task Join_FormerMemberAtPersonLimit_AdmitsJoin()
    {
        await using var api = await StartApiAsync("Sync:DataTypes:testBoard:MaxMembersPerScope", "2");
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var (formerMemberId, _) = await SharingSteps.AddFormerMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        var joiner = await SyncTestDevice.SignInAsync(api);

        await SharingSteps.AddMemberAsync(api, owner, joiner, boardId);

        Assert.Equal(
            SyncMemberState.Former,
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == formerMemberId).State
        );
    }

    [Fact]
    public async Task Join_FormerMembershipAtForeignLimit_AdmitsJoin()
    {
        await using var api = await StartApiAsync("Sync:Membership:MaxForeignScopesPerAccount", "1");
        var (firstOwner, firstBoardId) = await SharingSteps.CreateBoardAsync(api);
        var (secondOwner, secondBoardId) = await SharingSteps.CreateBoardAsync(api);
        var joiner = await SyncTestDevice.SignInAsync(api);
        var (formerMemberId, _) = await SharingSteps.AddFormerMemberAsync(api, firstOwner, joiner, firstBoardId);

        await SharingSteps.AddMemberAsync(api, secondOwner, joiner, secondBoardId);

        Assert.Equal(
            SyncMemberState.Former,
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, firstBoardId), entry => entry.Id == formerMemberId).State
        );
    }

    [Fact]
    public async Task Join_ConcurrentAtPersonLimit_AdmitsExactlyOne()
    {
        var connectionString = postgres.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:DataTypes:testBoard:MaxMembersPerScope"] = "2" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var secret = (await owner.CreateValidInvitationAsync(boardId)).GetSecret();
        var first = await SyncTestDevice.SignInAsync(api);
        var second = await SyncTestDevice.SignInAsync(api);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> firstJoin;
        Task<HttpResponseMessage> secondJoin;
        await using (await administration.LockScopeRowAsync(boardId))
        {
            firstJoin = first.JoinAsync(secret);
            secondJoin = second.JoinAsync(secret);
            await administration.WaitForLockWaitersAsync(2);
        }

        using var firstResponse = await firstJoin;
        using var secondResponse = await secondJoin;

        var rejected = Assert.Single(new[] { firstResponse, secondResponse }, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.ScopeFull);
        Assert.Equal(2, (await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Count);
    }

    [Fact]
    public async Task Join_ConcurrentOfOneAccountAtForeignLimit_AdmitsExactlyOne()
    {
        var connectionString = postgres.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:Membership:MaxForeignScopesPerAccount"] = "1" },
            testDataTypes: true
        );
        var (firstOwner, firstBoardId) = await SharingSteps.CreateBoardAsync(api);
        var (secondOwner, secondBoardId) = await SharingSteps.CreateBoardAsync(api);
        var firstSecret = (await firstOwner.CreateValidInvitationAsync(firstBoardId)).GetSecret();
        var secondSecret = (await secondOwner.CreateValidInvitationAsync(secondBoardId)).GetSecret();
        var joiner = await SyncTestDevice.SignInAsync(api);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> firstJoin;
        Task<HttpResponseMessage> secondJoin;
        await using (await administration.LockScopeRowAsync(joiner.PersonalScopeId))
        {
            firstJoin = joiner.JoinAsync(firstSecret);
            secondJoin = joiner.JoinAsync(secondSecret);
            await administration.WaitForLockWaitersAsync(2);
        }

        using var firstResponse = await firstJoin;
        using var secondResponse = await secondJoin;

        var rejected = Assert.Single(new[] { firstResponse, secondResponse }, response => response.StatusCode != HttpStatusCode.OK);
        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.MembershipLimitReached);
        var joinedEntries = (await SharedScopeQueries.ReadMemberEntriesAsync(api, firstBoardId))
            .Concat(await SharedScopeQueries.ReadMemberEntriesAsync(api, secondBoardId))
            .Where(entry => entry.AccountId == joiner.AccountId);
        Assert.Single(joinedEntries);
    }

    [Fact]
    public async Task Offer_ConcurrentWithJoinOfOwnerAtForeignLimit_AdmitsExactlyOne()
    {
        var connectionString = postgres.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:Membership:MaxForeignScopesPerAccount"] = "1" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var (otherOwner, otherBoardId) = await SharingSteps.CreateBoardAsync(api);
        var recipientId = await SharingSteps.AddMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        var secret = (await otherOwner.CreateValidInvitationAsync(otherBoardId)).GetSecret();
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> offer;
        Task<HttpResponseMessage> join;
        await using (await administration.LockScopeRowAsync(owner.PersonalScopeId))
        {
            offer = owner.OfferOwnershipAsync(boardId, recipientId);
            join = owner.JoinAsync(secret);
            await administration.WaitForLockWaitersAsync(2);
        }

        using var offerResponse = await offer;
        using var joinResponse = await join;

        var rejected = Assert.Single(new[] { offerResponse, joinResponse }, response => !response.IsSuccessStatusCode);
        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.MembershipLimitReached);
        var offered = (await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Any(entry => entry.OwnershipOfferedAt is not null);
        var joined = (await SharedScopeQueries.ReadMemberEntriesAsync(api, otherBoardId)).Any(entry => entry.AccountId == owner.AccountId);
        Assert.NotEqual(offered, joined);
    }

    [Fact]
    public async Task PreviewAndJoin_ShareOneMinuteWindow_Returns429WithRetryAfter()
    {
        await using var api = await StartApiAsync("Sharing:RateLimits:InvitationUsesPerMinute", "2");
        var windowStart = Stopwatch.GetTimestamp();
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var secret = (await owner.CreateValidInvitationAsync(boardId)).GetSecret();
        var joiner = await SyncTestDevice.SignInAsync(api);
        var stranger = await SyncTestDevice.SignInAsync(api);
        await joiner.PreviewValidInvitationAsync(secret);
        await joiner.JoinValidAsync(secret);

        using var preview = await joiner.PreviewInvitationAsync(secret);
        using var join = await joiner.JoinAsync(secret);

        foreach (var rejected in new[] { preview, join })
        {
            await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
            // The window of a new partition starts at its first request, which comes after windowStart
            Assert.InRange(
                Assert.NotNull(rejected.Headers.RetryAfter?.Delta),
                TimeSpan.FromMinutes(1) - Stopwatch.GetElapsedTime(windowStart),
                TimeSpan.FromMinutes(1)
            );
        }

        using (var listed = await joiner.ListInvitationsAsync(boardId))
        {
            await SyncTestDevice.AssertProblemAsync(listed, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        }

        await stranger.PreviewValidInvitationAsync(secret);
    }

    private Task<ApiHost> StartApiAsync(string key, string value) =>
        ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), new Dictionary<string, string?> { [key] = value }, testDataTypes: true);
}
