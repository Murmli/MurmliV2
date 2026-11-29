using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;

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
}
