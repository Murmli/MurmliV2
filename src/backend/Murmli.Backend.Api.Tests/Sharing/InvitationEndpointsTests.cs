using System.Buffers.Text;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Sync.Protocol;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Sharing;

public class InvitationEndpointsTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private const string LinkPrefix = "https://invite.test/invite#";

    [Fact]
    public async Task CreateInvitation_ByOwner_ReturnsLinkWithSecretInFragment()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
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
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var (device, scopeId) = caller switch
        {
            "member" => (await SignInMemberAsync(owner, boardId), boardId),
            "stranger" => (await SyncTestDevice.SignInAsync(fixture.Api), boardId),
            "unknownScope" => (owner, Guid.NewGuid()),
            "personalScope" => (owner, owner.PersonalScopeId),
            _ => throw new ArgumentOutOfRangeException(nameof(caller), caller, "The theory has no caller with this name."),
        };
        var invitationIds = (await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId)).Select(stored => stored.Id).ToArray();

        using var created = await device.CreateInvitationAsync(scopeId);
        using var listed = await device.ListInvitationsAsync(scopeId);
        using var revoked = await device.RevokeInvitationAsync(scopeId, invitation.InvitationId);

        foreach (var response in new[] { created, listed, revoked })
        {
            await SyncTestDevice.AssertProblemAsync(response, expectedStatus, expectedProblemType);
        }

        var storedInvitations = await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId);
        Assert.Equal(invitationIds, storedInvitations.Select(stored => stored.Id));
        Assert.All(storedInvitations, stored => Assert.Null(stored.EndedAt));
    }

    [Fact]
    public async Task CreateInvitation_Second_KeepsFirstValid()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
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
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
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
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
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

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    public async Task ListInvitations_ScopeIsDeletedBetweenItsStatements_ReturnsScopeNotFound(int statementsBefore)
    {
        var read = new InterruptedRead("sync.");
        await using var api = await StartInterruptedAsync(read);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        await owner.CreateValidInvitationAsync(boardId);
        var otherDevice = owner.OtherDevice();
        read.Interruption = () => otherDevice.ApplyAllAsync(otherDevice.DeleteBoard(boardId, api.TimeProvider.GetUtcNow()));
        read.StatementsUntilInterruption = statementsBefore;

        using var response = await owner.ListInvitationsAsync(boardId);

        Assert.Equal(0, read.StatementsUntilInterruption);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
    }

    [Fact]
    public async Task ListInvitations_OwnershipIsTransferredAfterItsFirstStatement_ReturnsNotScopeOwner()
    {
        var read = new InterruptedRead("sync.");
        await using var api = await StartInterruptedAsync(read);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await SharingSteps.AddMemberAsync(api, owner, member, boardId);
        await owner.OfferOwnershipValidAsync(boardId, memberId);
        read.Interruption = () => member.AcceptOwnershipOfferValidAsync(boardId);
        read.StatementsUntilInterruption = 1;

        using var response = await owner.ListInvitationsAsync(boardId);

        Assert.Equal(0, read.StatementsUntilInterruption);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
    }

    [Fact]
    public async Task RevokeInvitation_Twice_SucceedsAndJoinFindsNone()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        var revokedAt = fixture.Api.TimeProvider.GetUtcNow();

        using var first = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId);
        fixture.Api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        using var second = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId);

        Assert.Equal(HttpStatusCode.NoContent, first.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, second.StatusCode);
        Assert.Equal<DateTimeOffset?>(revokedAt, Assert.Single(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId)).EndedAt);
        Assert.Empty((await ListValidInvitationsAsync(owner, boardId)).Invitations);
        using var join = await joiner.JoinAsync(invitation.GetSecret());
        await SyncTestDevice.AssertProblemAsync(join, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
    }

    [Fact]
    public async Task PreviewInvitation_Valid_ReturnsKindLabelOwnerNameNotMember()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var stranger = await SyncTestDevice.SignInAsync(fixture.Api);

        var preview = await stranger.PreviewValidInvitationAsync(invitation.GetSecret());

        Assert.Equal(new InvitationPreviewResponse(TestBoardType.ScopeKindName, "board", owner.DisplayName, IsMember: false), preview);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
    }

    [Fact]
    public async Task PreviewInvitation_EndedForMember_ReturnsPreviewWithIsMember()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var stranger = await SyncTestDevice.SignInAsync(fixture.Api);
        await member.JoinValidAsync(invitation.GetSecret());
        using (var revoked = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
        }

        var memberPreview = await member.PreviewValidInvitationAsync(invitation.GetSecret());
        var ownerPreview = await owner.PreviewValidInvitationAsync(invitation.GetSecret());
        using var strangerPreview = await stranger.PreviewInvitationAsync(invitation.GetSecret());

        Assert.Equal(new InvitationPreviewResponse(TestBoardType.ScopeKindName, "board", owner.DisplayName, IsMember: true), memberPreview);
        Assert.True(ownerPreview.IsMember);
        await SyncTestDevice.AssertProblemAsync(strangerPreview, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    public async Task PreviewInvitation_ScopeIsDeletedBetweenItsStatements_ReturnsInvitationNotFound(int statementsBefore)
    {
        var read = new InterruptedRead("sync.");
        await using var api = await StartInterruptedAsync(read);
        var (owner, boardId, invitation, stranger) = await InviteStrangerAsync(api);
        read.Interruption = () => owner.ApplyAllAsync(owner.DeleteBoard(boardId, api.TimeProvider.GetUtcNow()));
        read.StatementsUntilInterruption = statementsBefore;

        using var response = await stranger.PreviewInvitationAsync(invitation.GetSecret());

        Assert.Equal(0, read.StatementsUntilInterruption);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
    }

    [Fact]
    public async Task PreviewInvitation_ScopeIsDeletedAfterItsLabelIsRead_ReturnsInvitationNotFoundToMember()
    {
        // Without the dot it also counts the read of the label, because the test board lives in the schema synctest
        var read = new InterruptedRead("sync");
        await using var api = await StartInterruptedAsync(read);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var otherDevice = owner.OtherDevice();
        read.Interruption = () => otherDevice.ApplyAllAsync(otherDevice.DeleteBoard(boardId, api.TimeProvider.GetUtcNow()));
        read.StatementsUntilInterruption = 2;

        using var response = await owner.PreviewInvitationAsync(invitation.GetSecret());

        Assert.Equal(0, read.StatementsUntilInterruption);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    public async Task PreviewInvitation_IsRevokedBetweenItsStatements_ReturnsInvitationNotFound(int statementsBefore)
    {
        var read = new InterruptedRead("sync.");
        await using var api = await StartInterruptedAsync(read);
        var (owner, boardId, invitation, stranger) = await InviteStrangerAsync(api);
        read.Interruption = () => owner.RevokeInvitationAsync(boardId, invitation.InvitationId).SucceedAsync();
        read.StatementsUntilInterruption = statementsBefore;

        using var response = await stranger.PreviewInvitationAsync(invitation.GetSecret());

        Assert.Equal(0, read.StatementsUntilInterruption);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
    }

    [Theory]
    [InlineData("expired", HttpStatusCode.Gone, TestProblemTypes.InvitationExpired)]
    [InlineData("revoked", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("unknown", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("malformed", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("invalidCharacter", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("whiteSpace", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("padding", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("excessBits", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("missing", HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest)]
    public async Task PreviewAndJoin_InvalidInvitation_ReturnMatchingProblemAndAdmitNobody(
        string secretKind,
        HttpStatusCode expectedStatus,
        string expectedProblemType
    )
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        var secret = await PrepareSecretAsync(owner, boardId, invitation, secretKind);
        var scope = await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId);

        using var preview = await joiner.PreviewInvitationAsync(secret);
        using var join = await joiner.JoinAsync(secret);

        await SyncTestDevice.AssertProblemAsync(preview, expectedStatus, expectedProblemType);
        await SyncTestDevice.AssertProblemAsync(join, expectedStatus, expectedProblemType);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
        Assert.Equal(scope?.Version, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.Version);
    }

    [Fact]
    public async Task Join_ValidInvitation_EveryDeviceGetsFullStateAndOthersSeeMember()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var cardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateCard(boardId, cardId, fixture.Api.TimeProvider.GetUtcNow(), "card"));
        var ownerSecondDevice = owner.OtherDevice();
        await ownerSecondDevice.SyncAllAsync();
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        await joiner.SyncAllAsync();
        var joinerFreshDevice = joiner.OtherDevice();
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var scope = await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId);
        Assert.NotNull(scope);

        using var response = await joiner.JoinAsync(invitation.GetSecret());

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
        Assert.Equal(new JoinResponse(boardId), JsonSerializer.Deserialize<JoinResponse>(body, JsonSerializerOptions.Web));
        Assert.Equal(scope.Version + 1, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.Version);
        var entries = await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId);
        var ownerMemberId = Assert.Single(entries, entry => entry.AccountId == owner.AccountId).Id;
        var memberId = Assert.Single(entries, entry => entry.AccountId == joiner.AccountId).Id;
        foreach (var device in new[] { joiner, joinerFreshDevice })
        {
            var block = Assert.Single((await device.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
            Assert.True(block.FullState);
            Assert.Equal(new[] { boardId, cardId }.Order(), block.Records.Select(record => record.Id).Order());
            Assert.Equal(
                new[]
                {
                    new SyncMember(ownerMemberId, owner.DisplayName, "owner", "active", IsOwn: false, OwnershipOffered: false),
                    new SyncMember(memberId, joiner.DisplayName, "member", "active", IsOwn: true, OwnershipOffered: false),
                }.OrderBy(member => member.MemberId),
                block.Members.OrderBy(member => member.MemberId)
            );
        }

        var ownerBlock = Assert.Single((await ownerSecondDevice.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
        Assert.False(ownerBlock.FullState);
        Assert.Empty(ownerBlock.Records);
        Assert.Empty(ownerBlock.DeletedRecords);
        Assert.Contains(new SyncMember(memberId, joiner.DisplayName, "member", "active", IsOwn: false, OwnershipOffered: false), ownerBlock.Members);
        foreach (var responseBody in new[] { body }.Concat(joiner.ResponseBodies).Concat(joinerFreshDevice.ResponseBodies).Concat(ownerSecondDevice.ResponseBodies))
        {
            Assert.DoesNotContain(joiner.AccountId.ToString(), responseBody, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain(owner.AccountId.ToString(), responseBody, StringComparison.OrdinalIgnoreCase);
        }
    }

    [Fact]
    public async Task Join_Twice_SecondSucceedsUnchangedAfterInvitationEnded()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        await joiner.JoinValidAsync(invitation.GetSecret());
        using (var revoked = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
        }

        var scope = await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId);
        var entries = await ReadEntrySummariesAsync(boardId);

        var scopeId = await joiner.JoinValidAsync(invitation.GetSecret());

        Assert.Equal(boardId, scopeId);
        Assert.Equal(scope?.Version, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.Version);
        Assert.Equal(entries, await ReadEntrySummariesAsync(boardId));
    }

    [Fact]
    public async Task Join_ByOwner_ReturnsScopeIdUnchanged()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var scope = await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId);

        var scopeId = await owner.JoinValidAsync(invitation.GetSecret());

        Assert.Equal(boardId, scopeId);
        Assert.Equal(scope?.Version, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.Version);
        var entry = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId));
        Assert.Equal((owner.AccountId, "owner"), (entry.AccountId, entry.Role));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("not-a-uuid")]
    [InlineData("0f8fad5bd9cb469fa16570867728950e")]
    [InlineData("{0f8fad5b-d9cb-469f-a165-70867728950e}")]
    [InlineData("c232ab00-9414-11ec-b3c8-9f6bdeced846")]
    [InlineData("01936f8e-5b2a-7c3d-8e4f-a1b2c3d4e5f6")]
    public async Task Join_MissingOrNonV4OperationId_ReturnsInvalidRequest(string? operationId)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);

        using var response = await joiner.JoinWithOperationIdHeaderAsync(invitation.GetSecret(), operationId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
    }

    [Fact]
    public async Task Join_SameOperationIdRepeated_ReturnsFirstAnswer()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var latecomer = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberOperationId = Guid.NewGuid();
        var latecomerOperationId = Guid.NewGuid();
        using var joined = await member.JoinAsync(invitation.GetSecret(), memberOperationId);
        using (var revoked = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
        }

        using var rejected = await latecomer.JoinAsync(invitation.GetSecret(), latecomerOperationId);
        var newInvitation = await owner.CreateValidInvitationAsync(boardId);

        using var joinedAgain = await member.JoinAsync(invitation.GetSecret(), memberOperationId);
        using var rejectedAgain = await latecomer.JoinAsync(newInvitation.GetSecret(), latecomerOperationId);

        var cancellationToken = TestContext.Current.CancellationToken;
        Assert.Equal(HttpStatusCode.OK, joined.StatusCode);
        Assert.Equal(HttpStatusCode.OK, joinedAgain.StatusCode);
        Assert.Equal(await joined.Content.ReadAsStringAsync(cancellationToken), await joinedAgain.Content.ReadAsStringAsync(cancellationToken));
        await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        await SyncTestDevice.AssertProblemAsync(rejectedAgain, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        Assert.DoesNotContain(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.AccountId == latecomer.AccountId);
        Assert.Equal(boardId, await latecomer.JoinValidAsync(newInvitation.GetSecret()));
    }

    [Fact]
    public async Task Join_SameOperationIdInParallel_AppliesOnceAndReturnsSameAnswer()
    {
        var logRecords = new List<LogRecord>();
        var connectionString = fixture.CreateDatabaseConnectionString();
        await using (var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords, testDataTypes: true))
        {
            var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
            var secret = (await owner.CreateValidInvitationAsync(boardId)).GetSecret();
            var joiner = await SyncTestDevice.SignInAsync(api);
            var scope = await SharedScopeQueries.ReadScopeAsync(api, boardId);
            Assert.NotNull(scope);
            var operationId = Guid.NewGuid();
            var administration = new DatabaseAdministration(connectionString);
            Task<(HttpStatusCode StatusCode, string Body)>[] joins;
            await using (await administration.LockScopeRowAsync(boardId))
            {
                // The first join waits for the scope, the second for the uncommitted claim of the first
                joins =
                [
                    .. new[] { joiner, joiner.OtherDevice() }.Select(async device =>
                    {
                        using var response = await device.JoinAsync(secret, operationId);
                        return (response.StatusCode, await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
                    }),
                ];
                await administration.WaitForLockWaitersAsync(joins.Length);
            }

            var answers = await Task.WhenAll(joins);

            Assert.All(answers, answer => Assert.Equal((HttpStatusCode.OK, answers[0].Body), answer));
            Assert.Equal(new JoinResponse(boardId), JsonSerializer.Deserialize<JoinResponse>(answers[0].Body, JsonSerializerOptions.Web));
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.AccountId == joiner.AccountId);
            Assert.Equal(scope.Version + 1, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version);
        }

        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SyncInvitationUsed");
    }

    [Fact]
    public async Task Join_MarkedAccount_ReturnsAccountGone()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        fixture.Api.AuthService.FailingAuthUserId = joiner.AuthUserId;
        try
        {
            Assert.Equal(HttpStatusCode.BadGateway, await fixture.Api.DeleteMeAsync(joiner.AuthUserId));
        }
        finally
        {
            fixture.Api.AuthService.FailingAuthUserId = null;
        }

        using var response = await joiner.JoinAsync(invitation.GetSecret());

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
    }

    [Fact]
    public async Task Join_AccountMarkedWhileJoinWaits_ReturnsAccountGoneAndStoresNothing()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        var scope = await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId);
        var operationId = Guid.NewGuid();
        var administration = new DatabaseAdministration(fixture.ConnectionString);
        Task<HttpResponseMessage> join;
        fixture.Api.AuthService.FailingAuthUserId = joiner.AuthUserId;
        try
        {
            await using (await administration.LockProcessedCommandsTableAsync())
            {
                join = joiner.JoinAsync(invitation.GetSecret(), operationId);
                await administration.WaitForLockWaitersAsync(1);
                Assert.Equal(HttpStatusCode.BadGateway, await fixture.Api.DeleteMeAsync(joiner.AuthUserId));
            }
        }
        finally
        {
            fixture.Api.AuthService.FailingAuthUserId = null;
        }

        using var response = await join;

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
        Assert.Equal(scope?.Version, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.Version);
        Assert.DoesNotContain(
            await TestNoteQueries.ReadProcessedCommandsAsync(fixture.Api, joiner.AccountId),
            command => command.CommandId == operationId
        );
    }

    [Fact]
    public async Task Join_AccountDeletedWhileJoinWaits_ReturnsAccountGone()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        var administration = new DatabaseAdministration(fixture.ConnectionString);
        Task<HttpResponseMessage> join;
        Task<HeldTransaction> deletion;
        await using (await administration.LockProcessedCommandsTableAsync())
        {
            join = joiner.JoinAsync(invitation.GetSecret());
            await administration.WaitForLockWaitersAsync(1);
            // The deletion removes the account row, then waits to cascade into the processed commands
            deletion = administration.BeginUserDeletionAsync(joiner.AccountId);
            await administration.WaitForLockWaitersAsync(2);
        }

        await using (var heldDeletion = await deletion)
        {
            // The claim of the join now waits for the deleted account row and fails on its foreign key
            await administration.WaitForLockWaitersAsync(1);
            await heldDeletion.CommitAsync();
        }

        using var response = await join;

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
    }

    [Fact]
    public async Task Join_DuringRename_EndsWithLatestName()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        var administration = new DatabaseAdministration(fixture.ConnectionString);
        Task<HttpResponseMessage> join;
        Task<HttpResponseMessage> rename;
        await using (await administration.LockScopeRowAsync(boardId))
        {
            // The join reads the old name and waits for the scope, holding the personal scope the rename needs
            join = joiner.JoinAsync(invitation.GetSecret());
            await administration.WaitForLockWaitersAsync(1);
            rename = joiner.SetDisplayNameAsync("Anna");
            await administration.WaitForLockWaitersAsync(2);
        }

        using var joined = await join;
        using var renamed = await rename;

        Assert.Equal(HttpStatusCode.OK, joined.StatusCode);
        Assert.Equal(HttpStatusCode.OK, renamed.StatusCode);
        var memberId = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.AccountId == joiner.AccountId).Id;
        Assert.Contains(
            new SyncMember(memberId, "Anna", "member", "active", IsOwn: false, OwnershipOffered: false),
            Assert.Single((await owner.SyncAllAsync()).Scopes, block => block.ScopeId == boardId).Members
        );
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
            (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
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

    private static async Task<InvitationListResponse> ListValidInvitationsAsync(SyncTestDevice owner, Guid scopeId)
    {
        using var response = await owner.ListInvitationsAsync(scopeId);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var listing = await response.Content.ReadFromJsonAsync<InvitationListResponse>(TestContext.Current.CancellationToken);
        return Assert.IsType<InvitationListResponse>(listing);
    }

    [Fact]
    public async Task InvitationUses_RepeatedJoinAndPreviews_LogFirstJoinAndRejectedPreviewOnly()
    {
        var logRecords = new List<LogRecord>();
        Guid boardId;
        CreatedInvitationResponse invitation;
        await using (var api = await ApiHost.StartAsync(fixture.CreateDatabaseConnectionString(), logRecords: logRecords, testDataTypes: true))
        {
            (var owner, boardId) = await SharingSteps.CreateBoardAsync(api);
            invitation = await owner.CreateValidInvitationAsync(boardId);
            var joiner = await SyncTestDevice.SignInAsync(api);
            var stranger = await SyncTestDevice.SignInAsync(api);
            var operationId = Guid.NewGuid();
            await joiner.PreviewValidInvitationAsync(invitation.GetSecret());
            await joiner.JoinValidAsync(invitation.GetSecret(), operationId);
            await joiner.JoinValidAsync(invitation.GetSecret(), operationId);
            api.TimeProvider.Advance(TimeSpan.FromHours(1));
            using var expired = await stranger.PreviewInvitationAsync(invitation.GetSecret());
            await SyncTestDevice.AssertProblemAsync(expired, HttpStatusCode.Gone, TestProblemTypes.InvitationExpired);
        }

        var used = logRecords.Where(logRecord => logRecord.EventId.Name == "SyncInvitationUsed").ToList();
        Assert.Equal(2, used.Count);
        Assert.All(used, logRecord => Assert.Equal((3010, LogLevel.Information), (logRecord.EventId.Id, logRecord.LogLevel)));
        var join = used[0].Attributes!.ToDictionary();
        Assert.Equal("join", join["OperationKind"]);
        Assert.Equal(invitation.InvitationId, join["InvitationId"]);
        Assert.Equal(boardId, join["ScopeId"]);
        Assert.Equal("applied", join["Status"]);
        Assert.Null(join["Reason"]);
        var preview = used[1].Attributes!.ToDictionary();
        Assert.Equal("preview", preview["OperationKind"]);
        Assert.Equal(invitation.InvitationId, preview["InvitationId"]);
        Assert.Equal(boardId, preview["ScopeId"]);
        Assert.Equal("rejected", preview["Status"]);
        Assert.Equal("invitationExpired", preview["Reason"]);
    }

    private Task<ApiHost> StartInterruptedAsync(InterruptedRead read) =>
        ApiHost.StartAsync(fixture.CreateDatabaseConnectionString(), testDataTypes: true, interceptor: read);

    private static async Task<(
        SyncTestDevice Owner,
        Guid BoardId,
        CreatedInvitationResponse Invitation,
        SyncTestDevice Stranger
    )> InviteStrangerAsync(ApiHost api)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        return (owner, boardId, await owner.CreateValidInvitationAsync(boardId), await SyncTestDevice.SignInAsync(api));
    }

    private async Task<string?> PrepareSecretAsync(SyncTestDevice owner, Guid boardId, CreatedInvitationResponse invitation, string secretKind)
    {
        switch (secretKind)
        {
            case "expired":
                fixture.Api.TimeProvider.Advance(TimeSpan.FromHours(1));
                return invitation.GetSecret();
            case "revoked":
                using (var revoked = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId))
                {
                    Assert.Equal(HttpStatusCode.NoContent, revoked.StatusCode);
                }

                return invitation.GetSecret();
            case "unknown":
                return Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(32));
            case "malformed":
                return invitation.GetSecret()[1..];
            case "invalidCharacter":
                return "!" + invitation.GetSecret()[1..];
            case "whiteSpace":
                return invitation.GetSecret()[..^2] + "  ";
            case "padding":
                return invitation.GetSecret()[..^2] + "==";
            case "excessBits":
                // 43 characters carry 258 bits, B sets one of the two beyond the 32 bytes
                return invitation.GetSecret()[..^1] + "B";
            case "missing":
                return null;
            default:
                throw new ArgumentOutOfRangeException(nameof(secretKind), secretKind, "The theory has no secret with this name.");
        }
    }

    private async Task<List<(Guid Id, string Name, string Role, string State)>> ReadEntrySummariesAsync(Guid scopeId) =>
        [
            .. (await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, scopeId)).Select(entry =>
                (entry.Id, entry.Name, entry.Role, entry.State.Key)
            ),
        ];

    private async Task<SyncTestDevice> SignInMemberAsync(SyncTestDevice owner, Guid boardId)
    {
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        return member;
    }
}
