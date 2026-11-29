using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Sharing;

public class OwnershipEndpointsTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    [Fact]
    public async Task OfferThenAccept_SwapsRolesOldOwnerStaysMemberAndEndsInvitations()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        var previousOwnerId = await ReadMemberIdAsync(boardId, owner);
        await owner.CreateValidInvitationAsync(boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var version = await ReadVersionAsync(boardId);
        var now = fixture.Api.TimeProvider.GetUtcNow();

        await recipient.AcceptOwnershipOfferValidAsync(boardId);

        var scope = await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId);
        Assert.Equal(((Guid?)recipient.AccountId, version + 1), (scope?.OwnerAccountId, scope?.Version));
        var invitations = await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId);
        Assert.Equal(2, invitations.Count);
        Assert.All(invitations, invitation => Assert.Equal<DateTimeOffset?>(now, invitation.EndedAt));
        Assert.Equal(
            new[]
            {
                new SyncMember(previousOwnerId, owner.DisplayName, "member", "active", IsOwn: true, OwnershipOffered: false),
                new SyncMember(recipientId, recipient.DisplayName, "owner", "active", IsOwn: false, OwnershipOffered: false),
            },
            await SyncMembersAsync(owner, boardId)
        );
        Assert.Equal(
            new[]
            {
                new SyncMember(previousOwnerId, owner.DisplayName, "member", "active", IsOwn: false, OwnershipOffered: false),
                new SyncMember(recipientId, recipient.DisplayName, "owner", "active", IsOwn: true, OwnershipOffered: false),
            },
            await SyncMembersAsync(recipient, boardId)
        );
    }

    [Fact]
    public async Task Offer_NotEffectiveUntilAccepted()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);

        using var invitation = await recipient.CreateInvitationAsync(boardId);
        var deletion = Assert.Single(
            (await recipient.SyncAllAsync(recipient.DeleteBoard(boardId, fixture.Api.TimeProvider.GetUtcNow()))).Results
        );

        await SyncTestDevice.AssertProblemAsync(invitation, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        Assert.Equal(("rejected", "noAccess"), (deletion.Status, deletion.Reason));
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);
        Assert.Equal(
            new[] { ("owner", false), ("member", true) },
            (await SyncMembersAsync(owner, boardId)).Select(member => (member.Role, member.OwnershipOffered))
        );
        await owner.CreateValidInvitationAsync(boardId);
    }

    [Fact]
    public async Task Offer_VisibleOnlyToOwnerAndRecipient()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var bystander = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, bystander, boardId);

        await owner.OfferOwnershipValidAsync(boardId, recipientId);

        var ownerMembers = await SyncMembersAsync(owner, boardId);
        Assert.Equal(recipientId, Assert.Single(ownerMembers, member => member.OwnershipOffered).MemberId);
        var recipientMembers = await SyncMembersAsync(recipient, boardId);
        Assert.Equal(
            new SyncMember(recipientId, recipient.DisplayName, "member", "active", IsOwn: true, OwnershipOffered: true),
            Assert.Single(recipientMembers, member => member.OwnershipOffered)
        );
        var bystanderMembers = await SyncMembersAsync(bystander, boardId);
        Assert.Equal(3, bystanderMembers.Count);
        Assert.All(bystanderMembers, member => Assert.False(member.OwnershipOffered));
    }

    [Fact]
    public async Task Offer_ToOtherMember_ReplacesOpenOffer()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var firstRecipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var secondRecipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var firstRecipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, firstRecipient, boardId);
        var secondRecipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, secondRecipient, boardId);
        await owner.OfferOwnershipValidAsync(boardId, firstRecipientId);
        var version = await ReadVersionAsync(boardId);

        await owner.OfferOwnershipValidAsync(boardId, secondRecipientId);

        Assert.Equal(version + 1, await ReadVersionAsync(boardId));
        Assert.Equal(secondRecipientId, await ReadOfferedMemberIdAsync(boardId));
        Assert.All(await SyncMembersAsync(firstRecipient, boardId), member => Assert.False(member.OwnershipOffered));
        Assert.True(Assert.Single(await SyncMembersAsync(secondRecipient, boardId), member => member.IsOwn).OwnershipOffered);
    }

    [Theory]
    [InlineData("offer")]
    [InlineData("withdraw")]
    public async Task OfferOrWithdraw_ByMember_ReturnsNotScopeOwner(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var version = await ReadVersionAsync(boardId);

        using var response = operation == "offer" ? await member.OfferOwnershipAsync(boardId, memberId) : await member.WithdrawOwnershipOfferAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(recipientId, await ReadOfferedMemberIdAsync(boardId));
    }

    [Fact]
    public async Task Offer_ToMemberOfOtherScope_ReturnsMemberNotFound()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var (otherOwner, otherBoardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var otherMemberId = await SharingSteps.AddMemberAsync(fixture.Api, otherOwner, await SyncTestDevice.SignInAsync(fixture.Api), otherBoardId);
        var version = await ReadVersionAsync(boardId);

        using var response = await owner.OfferOwnershipAsync(boardId, otherMemberId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Null(await ReadOfferedMemberIdAsync(boardId));
        Assert.Null(await ReadOfferedMemberIdAsync(otherBoardId));
    }

    [Theory]
    [InlineData("former")]
    [InlineData("own")]
    public async Task Offer_ToFormerOrOwnEntry_ReturnsMemberNotFound(string target)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var (formerMemberId, _) = await SharingSteps.AddFormerMemberAsync(
            fixture.Api,
            owner,
            await SyncTestDevice.SignInAsync(fixture.Api),
            boardId
        );
        var targetId = target switch
        {
            "former" => formerMemberId,
            "own" => Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.AccountId == owner.AccountId).Id,
            _ => throw new ArgumentOutOfRangeException(nameof(target), target, "The theory has no target with this name."),
        };
        var version = await ReadVersionAsync(boardId);

        using var response = await owner.OfferOwnershipAsync(boardId, targetId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Null(await ReadOfferedMemberIdAsync(boardId));
    }

    [Theory]
    [InlineData("offer")]
    [InlineData("withdraw")]
    [InlineData("accept")]
    [InlineData("decline")]
    public async Task OwnershipOperation_ByStranger_ReturnsScopeNotFound(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var stranger = await SyncTestDevice.SignInAsync(fixture.Api);
        var version = await ReadVersionAsync(boardId);

        using var response = operation switch
        {
            "offer" => await stranger.OfferOwnershipAsync(boardId, recipientId),
            "withdraw" => await stranger.WithdrawOwnershipOfferAsync(boardId),
            "accept" => await stranger.AcceptOwnershipOfferAsync(boardId),
            "decline" => await stranger.DeclineOwnershipOfferAsync(boardId),
            _ => throw new ArgumentOutOfRangeException(nameof(operation), operation, "The theory has no operation with this name."),
        };

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(recipientId, await ReadOfferedMemberIdAsync(boardId));
    }

    [Fact]
    public async Task Accept_ByStrangerWithoutPersonalScope_ReturnsScopeNotFound()
    {
        var (_, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var stranger = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);
        var version = await ReadVersionAsync(boardId);

        using var response = await stranger.AcceptOwnershipOfferAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
    }

    [Theory]
    [InlineData("memberId")]
    [InlineData("operationId")]
    public async Task Offer_WithoutMemberIdOrOperationId_ReturnsInvalidRequest(string missing)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);

        using var response = missing switch
        {
            "memberId" => await owner.OfferOwnershipAsync(boardId, memberId: null),
            "operationId" => await owner.OfferOwnershipWithOperationIdHeaderAsync(boardId, recipientId, operationIdHeader: null),
            _ => throw new ArgumentOutOfRangeException(nameof(missing), missing, "The theory has nothing missing with this name."),
        };

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Null(await ReadOfferedMemberIdAsync(boardId));
    }

    [Theory]
    [InlineData("withdraw")]
    [InlineData("decline")]
    public async Task WithdrawOrDecline_ClearsOfferAndBumpsVersion(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var version = await ReadVersionAsync(boardId);

        using var response = operation == "withdraw" ? await owner.WithdrawOwnershipOfferAsync(boardId) : await recipient.DeclineOwnershipOfferAsync(boardId);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal(version + 1, await ReadVersionAsync(boardId));
        Assert.Null(await ReadOfferedMemberIdAsync(boardId));
        Assert.All(await SyncMembersAsync(owner, boardId), member => Assert.False(member.OwnershipOffered));
        Assert.All(await SyncMembersAsync(recipient, boardId), member => Assert.False(member.OwnershipOffered));
    }

    [Fact]
    public async Task Decline_ByOtherMember_SucceedsAndKeepsOffer()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var version = await ReadVersionAsync(boardId);

        using var response = await member.DeclineOwnershipOfferAsync(boardId);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(recipientId, await ReadOfferedMemberIdAsync(boardId));
    }

    [Theory]
    [InlineData("withdraw")]
    [InlineData("decline")]
    public async Task WithdrawOrDecline_WithoutOffer_SucceedsWithoutVersionChange(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        var version = await ReadVersionAsync(boardId);

        using var response = operation == "withdraw" ? await owner.WithdrawOwnershipOfferAsync(boardId) : await recipient.DeclineOwnershipOfferAsync(boardId);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal(version, await ReadVersionAsync(boardId));
    }

    [Theory]
    [InlineData("none")]
    [InlineData("toOtherMember")]
    public async Task Accept_WithoutOffer_ReturnsOwnershipOfferNotFound(string offer)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var otherMemberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        if (offer == "toOtherMember")
        {
            await owner.OfferOwnershipValidAsync(boardId, otherMemberId);
        }

        var version = await ReadVersionAsync(boardId);

        using var response = await member.AcceptOwnershipOfferAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.OwnershipOfferNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);
        Assert.Equal(offer == "toOtherMember" ? otherMemberId : (Guid?)null, await ReadOfferedMemberIdAsync(boardId));
    }

    [Fact]
    public async Task Accept_AboveOwnedLimit_RejectsKeepsOwnerAndOffer()
    {
        // TestBoardType allows five owned boards per account
        const int ownedBoardLimit = 5;
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        var now = fixture.Api.TimeProvider.GetUtcNow();
        Guid[] ownBoardIds = [.. Enumerable.Range(0, ownedBoardLimit).Select(_ => Guid.NewGuid())];
        await recipient.ApplyAllAsync([.. ownBoardIds.Select(ownBoardId => recipient.CreateBoard(ownBoardId, now, "own board"))]);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var version = await ReadVersionAsync(boardId);

        using var response = await recipient.AcceptOwnershipOfferAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.OwnedScopeLimitReached);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);
        Assert.Equal(recipientId, await ReadOfferedMemberIdAsync(boardId));
        await recipient.ApplyAllAsync(recipient.DeleteBoard(ownBoardIds[0], now));
        await recipient.AcceptOwnershipOfferValidAsync(boardId);
        Assert.Equal(recipient.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);
    }

    [Fact]
    public async Task Accept_OwnerMarkedForDeletion_ReturnsScopeNotFound()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var administration = new DatabaseAdministration(fixture.ConnectionString);
        Task<HttpResponseMessage> accept;
        Task<HttpStatusCode> ownerDeletion;
        // Queued before the deletion, the accept gets the scope first and finds the owner already marked
        await using (await administration.LockScopeRowAsync(boardId))
        {
            accept = recipient.AcceptOwnershipOfferAsync(boardId);
            await administration.WaitForLockWaitersAsync(1);
            ownerDeletion = fixture.Api.DeleteMeAsync(owner.AuthUserId);
            await administration.WaitForLockWaitersAsync(2);
        }

        using var response = await accept;

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        Assert.Equal(HttpStatusCode.NoContent, await ownerDeletion);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId));
    }

    [Fact]
    public async Task Accept_PreviousOwnerQueuedRootDelete_RejectedNoAccessAndScopeStays()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        var previousOwnerId = await ReadMemberIdAsync(boardId, owner);
        var queuedDelete = owner.DeleteBoard(boardId, fixture.Api.TimeProvider.GetUtcNow());
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        await recipient.AcceptOwnershipOfferValidAsync(boardId);

        var deletion = await owner.SyncAllAsync(queuedDelete);

        var result = Assert.Single(deletion.Results);
        Assert.Equal(("rejected", "noAccess"), (result.Status, result.Reason));
        Assert.DoesNotContain(deletion.RemovedScopes, removedScope => removedScope.ScopeId == boardId);
        Assert.NotNull(await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId));
        Assert.Contains((await recipient.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
        using (var removal = await owner.RemoveMemberAsync(boardId, recipientId))
        {
            await SyncTestDevice.AssertProblemAsync(removal, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        }

        await recipient.RemoveMemberValidAsync(boardId, previousOwnerId);
        Assert.Contains(new SyncRemovedScope(boardId, false), (await owner.SyncAllAsync()).RemovedScopes);
    }

    [Theory]
    [InlineData("leave")]
    [InlineData("remove")]
    public async Task LeaveOrRemoveOfRecipient_EndsOffer(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        // The card keeps the recipient's entry as a former one, which must not keep the offer
        await recipient.ApplyAllAsync(recipient.CreateCard(boardId, Guid.NewGuid(), fixture.Api.TimeProvider.GetUtcNow(), "card"));
        await owner.OfferOwnershipValidAsync(boardId, recipientId);

        if (operation == "leave")
        {
            await recipient.LeaveValidAsync(boardId);
        }
        else
        {
            await owner.RemoveMemberValidAsync(boardId, recipientId);
        }

        var entry = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.Id == recipientId);
        Assert.Equal((SyncMemberState.Former, null), (entry.State, entry.OwnershipOfferedAt));
        Assert.All(await SyncMembersAsync(owner, boardId), member => Assert.False(member.OwnershipOffered));
    }

    [Fact]
    public async Task Offer_SameOperationIdRepeated_ReturnsFirstAnswer()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        var operationId = Guid.NewGuid();
        await owner.OfferOwnershipValidAsync(boardId, recipientId, operationId);
        using (var withdrawn = await owner.WithdrawOwnershipOfferAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.NoContent, withdrawn.StatusCode);
        }

        var version = await ReadVersionAsync(boardId);

        await owner.OfferOwnershipValidAsync(boardId, recipientId, operationId);

        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Null(await ReadOfferedMemberIdAsync(boardId));
        var stored = Assert.Single(
            await TestNoteQueries.ReadProcessedCommandsAsync(fixture.Api, owner.AccountId),
            command => command.CommandId == operationId
        );
        Assert.Equal(("offerOwnership", boardId, recipientId, SyncResultStatus.Applied), (stored.Kind, stored.ScopeId, stored.RecordId, stored.Status));
    }

    [Fact]
    public async Task Accept_SameOperationIdRepeated_ReturnsFirstAnswer()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var recipient = await SyncTestDevice.SignInAsync(fixture.Api);
        var recipientId = await SharingSteps.AddMemberAsync(fixture.Api, owner, recipient, boardId);
        var operationId = Guid.NewGuid();
        using (var first = await recipient.AcceptOwnershipOfferAsync(boardId, operationId))
        {
            await SyncTestDevice.AssertProblemAsync(first, HttpStatusCode.NotFound, TestProblemTypes.OwnershipOfferNotFound);
        }

        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var version = await ReadVersionAsync(boardId);

        using var repeated = await recipient.AcceptOwnershipOfferAsync(boardId, operationId);

        await SyncTestDevice.AssertProblemAsync(repeated, HttpStatusCode.NotFound, TestProblemTypes.OwnershipOfferNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);
        Assert.Equal(recipientId, await ReadOfferedMemberIdAsync(boardId));
        var stored = Assert.Single(
            await TestNoteQueries.ReadProcessedCommandsAsync(fixture.Api, recipient.AccountId),
            command => command.CommandId == operationId
        );
        Assert.Equal(
            ("acceptOwnershipOffer", boardId, boardId, SyncResultStatus.Rejected, "ownershipOfferNotFound"),
            (stored.Kind, stored.ScopeId, stored.RecordId, stored.Status, stored.Reason)
        );
    }

    private static async Task<IReadOnlyList<SyncMember>> SyncMembersAsync(SyncTestDevice device, Guid scopeId) =>
        Assert.Single((await device.SyncAllAsync()).Scopes, block => block.ScopeId == scopeId).Members;

    private async Task<long?> ReadVersionAsync(Guid scopeId) => (await SharedScopeQueries.ReadScopeAsync(fixture.Api, scopeId))?.Version;

    private async Task<Guid> ReadMemberIdAsync(Guid scopeId, SyncTestDevice device) =>
        Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, scopeId), entry => entry.AccountId == device.AccountId).Id;

    private async Task<Guid?> ReadOfferedMemberIdAsync(Guid scopeId) =>
        (await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, scopeId)).SingleOrDefault(entry => entry.OwnershipOfferedAt is not null)?.Id;
}
