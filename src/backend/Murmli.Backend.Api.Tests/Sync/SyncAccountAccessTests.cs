using System.Net;
using System.Text.Json.Nodes;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Protocol;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncAccountAccessTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private static readonly TestAccountAccess Nothing = new(MayWrite: false, MayShare: false, MayTakeOverOwnership: false);

    private static readonly string[] DataTypes = [.. SyncTestDevice.AllDataTypes, SyncTestDevice.AccountStatusDataType];

    private DateTimeOffset Now => fixture.Api.TimeProvider.GetUtcNow();

    [Theory]
    [InlineData("displayName")]
    [InlineData("join")]
    public async Task RequestBeforeTheFirstSync_CreatesStatusWithThePersonalScope(string request)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);

        if (request == "join")
        {
            await device.JoinValidAsync(invitation.GetSecret());
        }
        else
        {
            using var response = await device.SetDisplayNameAsync("Alice");
            Assert.True(response.IsSuccessStatusCode);
        }

        Assert.NotNull(await AccountStatusSteps.ReadStatusAsync(fixture.Api, device.AccountId));
    }

    [Fact]
    public async Task Sync_AccountMayNotWrite_RejectsEveryCommandButTheDeletionOfAnOwnScope()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var noteId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateNote(noteId, Now, "kept"));
        fixture.Api.AccountAccess.Set(owner.AccountId, Nothing);

        var response = await owner.SyncAsync(
            DataTypes,
            [
                owner.CreateNote(Guid.NewGuid(), Now, "new"),
                owner.SetNoteFields(noteId, Now, SyncTestCommands.TitleFields("changed")),
                owner.DeleteNote(noteId, Now),
                owner.CreateBoard(Guid.NewGuid(), Now, "new"),
                owner.SetBoardTitle(boardId, Now, "changed"),
                owner.CreateCard(boardId, Guid.NewGuid(), Now, "new"),
                owner.DeleteBoard(boardId, Now),
            ]
        );

        Assert.Equal(
            [.. Enumerable.Repeat(("rejected", (string?)"accountMayNotWrite"), 6), ("applied", null)],
            response.Results.Select(result => (result.Status, result.Reason))
        );
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId));
        var personal = Assert.Single(response.Scopes, block => block.ScopeId == owner.PersonalScopeId);
        Assert.False(
            Assert
                .Single(personal.Records, record => record.DataType == SyncTestDevice.AccountStatusDataType)
                .Fields.GetProperty("mayWrite")
                .GetBoolean()
        );
        // The device gets back what it has changed optimistically
        Assert.Equal("kept", Assert.Single(personal.Records, record => record.Id == noteId).Fields.GetProperty("title").GetString());
    }

    [Fact]
    public async Task Sync_CommandRepeatedAfterTheAnswerChanged_KeepsItsFirstResult()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        var applied = device.CreateNote(Guid.NewGuid(), Now, "applied");
        var rejected = device.CreateNote(Guid.NewGuid(), Now, "rejected");
        await device.ApplyAllAsync(applied);
        fixture.Api.AccountAccess.Set(device.AccountId, Nothing);
        Assert.Equal("accountMayNotWrite", Assert.Single((await device.SyncAsync(rejected)).Results).Reason);

        var repeatedWithoutPermission = Assert.Single((await device.SyncAsync(applied)).Results);
        fixture.Api.AccountAccess.Set(device.AccountId, TestAccountAccess.Everything);
        var repeatedWithPermission = Assert.Single((await device.SyncAsync(rejected)).Results);

        Assert.Equal(("alreadyProcessed", (string?)"applied"), (repeatedWithoutPermission.Status, repeatedWithoutPermission.Original?.Status));
        Assert.Equal(
            ("alreadyProcessed", "rejected", "accountMayNotWrite"),
            (repeatedWithPermission.Status, repeatedWithPermission.Original?.Status, repeatedWithPermission.Original?.Reason)
        );
    }

    [Theory]
    [InlineData("unknownField", "invalid")]
    [InlineData("clockAhead", "clockAhead")]
    public async Task Sync_AccountMayNotWrite_ReportsTheReasonOfTheCommandFirst(string scenario, string expectedReason)
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        fixture.Api.AccountAccess.Set(device.AccountId, Nothing);
        var command = device.CreateNote(Guid.NewGuid(), scenario == "clockAhead" ? Now.AddDays(30) : Now, "note");

        var response = await device.SyncAsync(
            scenario == "unknownField" ? SyncTestCommands.WithField(command, "unknown", "value") : command
        );

        Assert.Equal(expectedReason, Assert.Single(response.Results).Reason);
    }

    [Fact]
    public async Task ServerWrite_AccountMayNotWrite_IsApplied()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        fixture.Api.AccountAccess.Set(device.AccountId, Nothing);

        var result = await fixture.Api.WriteAsServerAsync(
            new SyncServerCommand(
                Guid.NewGuid(),
                SyncActor.OnBehalfOf(device.AccountId),
                SyncCommandKind.Create,
                device.PersonalScopeId,
                "testNote",
                Guid.NewGuid(),
                new Dictionary<string, System.Text.Json.JsonElement> { ["title"] = System.Text.Json.JsonSerializer.SerializeToElement("server") }
            )
        );

        Assert.Equal("applied", result.Status);
    }

    [Fact]
    public async Task SharedScope_OwnerMayNotWrite_MembersKeepWriting()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        fixture.Api.AccountAccess.Set(owner.AccountId, Nothing);

        var byMember = await member.SyncAllAsync(member.CreateCard(boardId, Guid.NewGuid(), Now, "member"));
        var byOwner = await owner.SyncAllAsync(owner.CreateCard(boardId, Guid.NewGuid(), Now, "owner"));

        Assert.Equal("applied", Assert.Single(byMember.Results).Status);
        Assert.Equal("accountMayNotWrite", Assert.Single(byOwner.Results).Reason);
        Assert.Single(byOwner.Scopes.Single(block => block.ScopeId == boardId).Records, record => record.DataType == "testCard");
    }

    [Fact]
    public async Task CreateInvitation_AccountMayNotShare_ReturnsProblemOnlyToTheOwner()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var existing = await owner.CreateValidInvitationAsync(boardId);
        fixture.Api.AccountAccess.Set(owner.AccountId, TestAccountAccess.Everything with { MayShare = false });
        fixture.Api.AccountAccess.Set(member.AccountId, TestAccountAccess.Everything with { MayShare = false });

        using var byOwner = await owner.CreateInvitationAsync(boardId);
        using var byMember = await member.CreateInvitationAsync(boardId);
        using var ofUnknownScope = await owner.CreateInvitationAsync(Guid.NewGuid());

        await SyncTestDevice.AssertProblemAsync(byOwner, HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotShare);
        await SyncTestDevice.AssertProblemAsync(byMember, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        await SyncTestDevice.AssertProblemAsync(ofUnknownScope, HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        // What has been shared stays shared, so the existing link still works
        var joining = await SyncTestDevice.SignInAsync(fixture.Api);
        await joining.JoinValidAsync(existing.GetSecret());
    }

    [Fact]
    public async Task AcceptOwnershipOffer_AccountMayNotTakeOver_ReturnsProblemAndKeepsTheOffer()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await owner.OfferOwnershipValidAsync(boardId, memberId);
        fixture.Api.AccountAccess.Set(member.AccountId, TestAccountAccess.Everything with { MayTakeOverOwnership = false });
        var operationId = Guid.NewGuid();

        using var refused = await member.AcceptOwnershipOfferAsync(boardId, operationId);
        fixture.Api.AccountAccess.Set(member.AccountId, TestAccountAccess.Everything);
        using var repeated = await member.AcceptOwnershipOfferAsync(boardId, operationId);
        await SyncTestDevice.AssertProblemAsync(refused, HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotTakeOverOwnership);
        await SyncTestDevice.AssertProblemAsync(repeated, HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotTakeOverOwnership);
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);

        await member.AcceptOwnershipOfferValidAsync(boardId);

        Assert.Equal(member.AccountId, (await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId))?.OwnerAccountId);
    }

    [Fact]
    public async Task Membership_AccountMayDoNothing_KeepsEveryOperationButInvitingAndTakingOver()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var other = await SyncTestDevice.SignInAsync(fixture.Api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        foreach (var device in new[] { owner, member, other })
        {
            fixture.Api.AccountAccess.Set(device.AccountId, Nothing);
        }

        await member.JoinValidAsync(invitation.GetSecret());
        await other.JoinValidAsync(invitation.GetSecret());
        var entries = await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId);
        var memberId = Assert.Single(entries, entry => entry.AccountId == member.AccountId).Id;
        await owner.OfferOwnershipValidAsync(boardId, memberId);
        using var declined = await member.DeclineOwnershipOfferAsync(boardId);
        await owner.OfferOwnershipValidAsync(boardId, memberId);
        using var withdrawn = await owner.WithdrawOwnershipOfferAsync(boardId);
        await member.LeaveValidAsync(boardId);
        await owner.RemoveMemberValidAsync(boardId, Assert.Single(entries, entry => entry.AccountId == other.AccountId).Id);
        using var revoked = await owner.RevokeInvitationAsync(boardId, invitation.InvitationId);
        using var ended = await owner.EndSharingAsync(boardId);
        var deletion = await fixture.Api.DeleteMeAsync(member.AuthUserId);

        Assert.All(new[] { declined, withdrawn, revoked, ended }, response => Assert.True(response.IsSuccessStatusCode));
        Assert.Equal(HttpStatusCode.NoContent, deletion);
    }

    [Fact]
    public async Task RefreshAccountStatus_ChangedAnswer_NudgesTheOpenStreamOfTheDevice()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");
        fixture.Api.AccountAccess.Set(device.AccountId, Nothing);

        await using (var scope = fixture.Api.Services.CreateAsyncScope())
        {
            await scope
                .ServiceProvider.GetRequiredService<SyncAccountLifecycle>()
                .RefreshAccountStatusAsync(device.AccountId, TestContext.Current.CancellationToken);
        }

        await stream.ReadEventAsync("changed");
        var record = Assert.Single(Assert.Single((await device.SyncAsync([SyncTestDevice.AccountStatusDataType], [])).Scopes).Records);
        Assert.False(record.Fields.GetProperty("mayWrite").GetBoolean());
    }
}
