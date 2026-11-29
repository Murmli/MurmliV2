using System.Buffers.Text;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Sharing;

public class InvitationEndpointsTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private const string LinkPrefix = "https://invite.test/invite#";

    [Fact]
    public async Task CreateInvitation_ByOwner_ReturnsLinkWithSecretInFragment()
    {
        var (owner, boardId) = await CreateBoardAsync(fixture.Api);
        var now = fixture.Api.TimeProvider.GetUtcNow();

        var invitation = await owner.CreateValidInvitationAsync(boardId);

        Assert.StartsWith(LinkPrefix, invitation.Link, StringComparison.Ordinal);
        var secret = Base64Url.DecodeFromChars(invitation.Link.AsSpan(LinkPrefix.Length));
        Assert.Equal(32, secret.Length);
        Assert.Equal(now.AddHours(1).ToUnixTimeMilliseconds(), invitation.ExpiresAt);
        var stored = Assert.Single(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId));
        Assert.Equal(invitation.InvitationId, stored.Id);
        Assert.Equal(SHA256.HashData(secret), stored.SecretHash);
        Assert.Null(stored.EndedAt);
    }

    [Theory]
    [InlineData("member", HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner)]
    [InlineData("stranger", HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound)]
    [InlineData("unknownScope", HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound)]
    [InlineData("personalScope", HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound)]
    public async Task InvitationEndpoints_ByMemberStrangerOrPersonalScope_ReturnMatchingProblem(
        string caller,
        HttpStatusCode expectedStatus,
        string expectedProblemType
    )
    {
        var (owner, boardId) = await CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var (device, scopeId) = caller switch
        {
            "member" => (await SignInMemberAsync(boardId), boardId),
            "stranger" => (await SyncTestDevice.SignInAsync(fixture.Api), boardId),
            "unknownScope" => (owner, Guid.NewGuid()),
            "personalScope" => (owner, owner.PersonalScopeId),
            _ => throw new ArgumentOutOfRangeException(nameof(caller), caller, "The theory has no caller with this name."),
        };

        using var created = await device.CreateInvitationAsync(scopeId);
        using var listed = await device.ListInvitationsAsync(scopeId);
        using var revoked = await device.RevokeInvitationAsync(scopeId, invitation.InvitationId);

        foreach (var response in new[] { created, listed, revoked })
        {
            await SyncTestDevice.AssertProblemAsync(response, expectedStatus, expectedProblemType);
        }

        var stored = Assert.Single(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId));
        Assert.Equal(invitation.InvitationId, stored.Id);
        Assert.Null(stored.EndedAt);
    }

    [Fact]
    public async Task CreateInvitation_Second_KeepsFirstValid()
    {
        var (owner, boardId) = await CreateBoardAsync(fixture.Api);
        var first = await owner.CreateValidInvitationAsync(boardId);

        var second = await owner.CreateValidInvitationAsync(boardId);

        Assert.NotEqual(first.Link, second.Link);
        Assert.Equal(
            new[] { first.InvitationId, second.InvitationId }.Order(),
            (await ListValidInvitationsAsync(owner, boardId)).Invitations.Select(invitation => invitation.InvitationId).Order()
        );
    }

    [Fact]
    public async Task CreateInvitation_AtMaximum_RejectsAndRevokedOrExpiredOnesDoNotCount()
    {
        var (owner, boardId) = await CreateBoardAsync(fixture.Api);
        var invitations = new List<CreatedInvitationResponse>();
        for (var index = 0; index < 10; index++)
        {
            invitations.Add(await owner.CreateValidInvitationAsync(boardId));
        }

        using var rejected = await owner.CreateInvitationAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.InvitationLimitReached);
        Assert.Equal(10, (await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId)).Count);
        using (var revoked = await owner.RevokeInvitationAsync(boardId, invitations[0].InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
        }

        await owner.CreateValidInvitationAsync(boardId);
        using var rejectedAgain = await owner.CreateInvitationAsync(boardId);
        await SyncTestDevice.AssertProblemAsync(rejectedAgain, HttpStatusCode.Conflict, TestProblemTypes.InvitationLimitReached);
        fixture.Api.TimeProvider.Advance(TimeSpan.FromHours(1));
        var afterExpiry = await owner.CreateValidInvitationAsync(boardId);
        Assert.Equal(
            afterExpiry.InvitationId,
            Assert.Single((await ListValidInvitationsAsync(owner, boardId)).Invitations).InvitationId
        );
    }

    [Fact]
    public async Task ListInvitations_ReturnsValidOnesWithExpiryAndServerTime()
    {
        var (owner, boardId) = await CreateBoardAsync(fixture.Api);
        await owner.CreateValidInvitationAsync(boardId);
        fixture.Api.TimeProvider.Advance(TimeSpan.FromMinutes(30));
        var earlier = await owner.CreateValidInvitationAsync(boardId);
        var revoked = await owner.CreateValidInvitationAsync(boardId);
        using (var revocation = await owner.RevokeInvitationAsync(boardId, revoked.InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revocation.StatusCode);
        }

        fixture.Api.TimeProvider.Advance(TimeSpan.FromMinutes(30));
        var later = await owner.CreateValidInvitationAsync(boardId);
        var now = fixture.Api.TimeProvider.GetUtcNow();

        var listing = await ListValidInvitationsAsync(owner, boardId);

        Assert.Equal(
            new[]
            {
                new InvitationResponse(earlier.InvitationId, earlier.ExpiresAt),
                new InvitationResponse(later.InvitationId, later.ExpiresAt),
            },
            listing.Invitations
        );
        Assert.Equal(now.ToUnixTimeMilliseconds(), listing.ServerTime);
    }

    [Fact]
    public async Task RevokeInvitation_Twice_Succeeds()
    {
        var (owner, boardId) = await CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var revokedAt = fixture.Api.TimeProvider.GetUtcNow();

        using var first = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId);
        fixture.Api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        using var second = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId);

        Assert.Equal(HttpStatusCode.NoContent, first.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, second.StatusCode);
        Assert.Equal<DateTimeOffset?>(revokedAt, Assert.Single(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId)).EndedAt);
        Assert.Empty((await ListValidInvitationsAsync(owner, boardId)).Invitations);
    }

    [Fact]
    public async Task CreateInvitation_ByOwner_LogsInvitationCreated()
    {
        var logRecords = new List<LogRecord>();
        SyncTestDevice owner;
        Guid boardId;
        CreatedInvitationResponse invitation;
        await using (var api = await ApiHost.StartAsync(fixture.CreateDatabaseConnectionString(), logRecords: logRecords, testDataTypes: true))
        {
            (owner, boardId) = await CreateBoardAsync(api);
            invitation = await owner.CreateValidInvitationAsync(boardId);
        }

        var created = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SyncInvitationCreated");
        Assert.Equal(3009, created.EventId.Id);
        Assert.Equal(LogLevel.Information, created.LogLevel);
        var attributes = created.Attributes!.ToDictionary();
        Assert.Equal(invitation.InvitationId, attributes["InvitationId"]);
        Assert.Equal(boardId, attributes["ScopeId"]);
        Assert.Equal(owner.AccountId, TestTelemetry.FindUserId(created));
    }

    private static async Task<(SyncTestDevice Owner, Guid BoardId)> CreateBoardAsync(ApiHost api)
    {
        var owner = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board"));
        return (owner, boardId);
    }

    private static async Task<InvitationListResponse> ListValidInvitationsAsync(SyncTestDevice owner, Guid scopeId)
    {
        using var response = await owner.ListInvitationsAsync(scopeId);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var listing = await response.Content.ReadFromJsonAsync<InvitationListResponse>(TestContext.Current.CancellationToken);
        return Assert.IsType<InvitationListResponse>(listing);
    }

    private async Task<SyncTestDevice> SignInMemberAsync(Guid boardId)
    {
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await new DatabaseAdministration(fixture.ConnectionString).InsertMemberEntryAsync(
            boardId,
            member.AccountId,
            fixture.Api.TimeProvider.GetUtcNow().AddMilliseconds(1),
            name: member.DisplayName
        );
        return member;
    }
}
