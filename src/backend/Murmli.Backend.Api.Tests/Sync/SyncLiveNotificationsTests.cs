using System.Net;
using System.Text.Json.Nodes;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Sync.Cleanup;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Live;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncLiveNotificationsTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private const int MaximumAccountIdsPerNotification = 200;

    private ApiHost Api => fixture.Api;

    [Fact]
    public async Task Sync_AppliedCommandInSharedScope_NotifiesAllActiveMembersWithOriginDevice()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var formerMember = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await SharingSteps.AddFormerMemberAsync(Api, owner, formerMember, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await member.ApplyAllAsync(member.CreateCard(boardId, Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "milk"));

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == member.DeviceId));
        Assert.Equal((LiveNotification.NudgeKind, member.AccountId), (nudge.Kind, nudge.OriginAccountId));
        AssertAccounts([owner.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task Sync_AppliedCommandInPersonalScope_NotifiesOnlyTheOwner()
    {
        var device = await SyncTestDevice.SignInAsync(Api);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await device.ApplyAllAsync(device.CreateNote(Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "note"));

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == device.DeviceId));
        Assert.Equal((LiveNotification.NudgeKind, device.AccountId), (nudge.Kind, nudge.OriginAccountId));
        AssertAccounts([device.AccountId], nudge);
    }

    [Fact]
    public async Task Sync_RejectedOrReplayedCommand_NotifiesNobody()
    {
        var device = await SyncTestDevice.SignInAsync(Api);
        var now = Api.TimeProvider.GetUtcNow();
        var create = device.CreateNote(Guid.NewGuid(), now, "note");
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);
        await device.ApplyAllAsync(create);
        var rejected = device.CreateNote(Guid.NewGuid(), now, TestNoteType.RejectingTitle);
        var applied = device.CreateNote(Guid.NewGuid(), now, "contrast");

        var response = await device.SyncAsync(create, rejected, applied);

        Assert.Equal(["alreadyProcessed", "rejected", "applied"], response.Results.Select(result => result.Status));
        Assert.Equal(2, (await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == device.DeviceId)).Count);
    }

    [Fact]
    public async Task Sync_CommitFails_NotifiesNobody()
    {
        var connectionString = fixture.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var noteId = Guid.NewGuid();
        var administration = new DatabaseAdministration(connectionString);
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);
        await device.ApplyAllAsync(device.CreateNote(noteId, api.TimeProvider.GetUtcNow(), "note"));
        await administration.FailCommitsOfScopeUpdatesAsync();

        var failed = await device.SyncAsync(device.SetNoteFields(noteId, api.TimeProvider.GetUtcNow(), new JsonObject { ["title"] = "failed" }));

        Assert.Equal("failed", Assert.Single(failed.Results).Status);
        await administration.StopFailingCommitsOfScopeUpdatesAsync();
        await device.ApplyAllAsync(device.SetNoteFields(noteId, api.TimeProvider.GetUtcNow(), new JsonObject { ["title"] = "contrast" }));
        Assert.Equal(2, (await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == device.DeviceId)).Count);
    }

    [Fact]
    public async Task RemoveMember_ActiveMember_NotifiesRemovedAndRemainingMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var removed = await SyncTestDevice.SignInAsync(Api);
        var remaining = await SyncTestDevice.SignInAsync(Api);
        var removedId = await SharingSteps.AddMemberAsync(Api, owner, removed, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, remaining, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await owner.RemoveMemberValidAsync(boardId, removedId);

        var nudge = await ReadMembershipNudgeAsync(recorder, owner);
        AssertAccounts([owner.AccountId, removed.AccountId, remaining.AccountId], nudge);
    }

    [Fact]
    public async Task Leave_ActiveMember_NotifiesLeaverAndRemainingMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var leaver = await SyncTestDevice.SignInAsync(Api);
        var remaining = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, leaver, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, remaining, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await leaver.LeaveValidAsync(boardId);

        var nudge = await ReadMembershipNudgeAsync(recorder, leaver);
        AssertAccounts([owner.AccountId, leaver.AccountId, remaining.AccountId], nudge);
    }

    [Fact]
    public async Task EndSharing_ScopeWithMembers_NotifiesOwnerAndRemovedMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var firstMember = await SyncTestDevice.SignInAsync(Api);
        var secondMember = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, firstMember, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, secondMember, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        using (var response = await owner.EndSharingAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        }

        var nudge = await ReadMembershipNudgeAsync(recorder, owner);
        AssertAccounts([owner.AccountId, firstMember.AccountId, secondMember.AccountId], nudge);
    }

    [Fact]
    public async Task Join_ValidInvitation_NotifiesJoinerAndMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var joiner = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await joiner.JoinValidAsync(invitation.GetSecret());

        var nudge = await ReadMembershipNudgeAsync(recorder, joiner);
        AssertAccounts([owner.AccountId, member.AccountId, joiner.AccountId], nudge);
    }

    [Fact]
    public async Task OfferOwnership_ActiveMember_NotifiesAllActiveMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var recipient = await SyncTestDevice.SignInAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var recipientId = await SharingSteps.AddMemberAsync(Api, owner, recipient, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await owner.OfferOwnershipValidAsync(boardId, recipientId);

        var nudge = await ReadMembershipNudgeAsync(recorder, owner);
        AssertAccounts([owner.AccountId, recipient.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task WriteAsServer_SystemActor_NotifiesWithoutOriginDevice()
    {
        var device = await SyncTestDevice.SignInAsync(Api);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        var result = await Api.WriteAsServerAsync(
            new SyncServerCommand(
                Guid.NewGuid(),
                SyncActor.System,
                SyncCommandKind.Create,
                device.PersonalScopeId,
                TestNoteType.DataTypeName,
                Guid.NewGuid(),
                SyncServerFields.Of(("title", "note"))
            )
        );

        Assert.Equal("applied", result.Status);
        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(device.AccountId)));
        Assert.Equal((LiveNotification.NudgeKind, (Guid?)null, (Guid?)null), (nudge.Kind, nudge.OriginAccountId, nudge.OriginDeviceId));
        AssertAccounts([device.AccountId], nudge);
    }

    [Fact]
    public async Task CleanupRun_UnreferencedFormerEntryRemoved_NotifiesActiveMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var (_, cardId) = await SharingSteps.AddFormerMemberAsync(Api, owner, member, boardId);
        await owner.ApplyAllAsync(owner.DeleteCard(boardId, cardId, Api.TimeProvider.GetUtcNow()));
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await Api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(owner.AccountId)));
        Assert.Equal((LiveNotification.NudgeKind, (Guid?)null, (Guid?)null), (nudge.Kind, nudge.OriginAccountId, nudge.OriginDeviceId));
        AssertAccounts([owner.AccountId], nudge);
    }

    [Fact]
    public async Task DeleteMe_AccountWithOwnedSharedScope_NotifiesGoneAndMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        Assert.Equal(HttpStatusCode.NoContent, await Api.DeleteMeAsync(owner.AuthUserId));

        var gone = Assert.Single(
            await recorder.ReadCommittedAsync(notification =>
                notification.Kind == LiveNotification.AccountGoneKind && notification.AccountIds.Contains(owner.AccountId)
            )
        );
        AssertAccounts([owner.AccountId], gone);
        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(member.AccountId)));
        Assert.Equal((LiveNotification.NudgeKind, (Guid?)null, (Guid?)null), (nudge.Kind, nudge.OriginAccountId, nudge.OriginDeviceId));
        AssertAccounts([owner.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task DeleteMe_ForeignMembership_NotifiesRemainingMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        Assert.Equal(HttpStatusCode.NoContent, await Api.DeleteMeAsync(member.AuthUserId));

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(owner.AccountId)));
        Assert.Equal((LiveNotification.NudgeKind, (Guid?)null, (Guid?)null), (nudge.Kind, nudge.OriginAccountId, nudge.OriginDeviceId));
        AssertAccounts([owner.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task Sync_ScopeWithMoreMembersThanOneMessageHolds_SplitsNotifications()
    {
        var connectionString = fixture.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { [$"Sync:DataTypes:{TestBoardType.DataTypeName}:MaxMembersPerScope"] = "1000" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var secret = (await owner.CreateValidInvitationAsync(boardId)).GetSecret();
        List<Guid> accountIds = [owner.AccountId];
        for (var memberIndex = 0; memberIndex < MaximumAccountIdsPerNotification; memberIndex++)
        {
            var member = await SyncTestDevice.SignInAsync(api, firstSync: false);
            await member.JoinValidAsync(secret);
            accountIds.Add(member.AccountId);
        }

        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await owner.ApplyAllAsync(owner.CreateCard(boardId, Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "milk"));

        var nudges = await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == owner.DeviceId);
        Assert.Equal(2, nudges.Count);
        Assert.Equal([MaximumAccountIdsPerNotification, 1], nudges.Select(nudge => nudge.AccountIds.Count).Order().Reverse());
        Assert.Equal(accountIds.Order(), nudges.SelectMany(nudge => nudge.AccountIds).Order());
    }

    [Fact]
    public async Task Sync_RootCreate_NotifiesOnlyTheCreator()
    {
        var device = await SyncTestDevice.SignInAsync(Api);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await device.ApplyAllAsync(device.CreateBoard(Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "board"));

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == device.DeviceId));
        AssertAccounts([device.AccountId], nudge);
    }

    [Fact]
    public async Task Sync_RecordDeleteInSharedScope_NotifiesAllActiveMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        var cardId = Guid.NewGuid();
        await member.ApplyAllAsync(member.CreateCard(boardId, cardId, Api.TimeProvider.GetUtcNow(), "milk"));
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await owner.ApplyAllAsync(owner.DeleteCard(boardId, cardId, Api.TimeProvider.GetUtcNow()));

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == owner.DeviceId));
        AssertAccounts([owner.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task Sync_RootDeleteOfSharedScope_NotifiesOwnerAndMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await owner.ApplyAllAsync(owner.DeleteBoard(boardId, Api.TimeProvider.GetUtcNow()));

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginDeviceId == owner.DeviceId));
        AssertAccounts([owner.AccountId, member.AccountId], nudge);
    }

    [Theory]
    [InlineData("withdraw")]
    [InlineData("decline")]
    public async Task WithdrawOrDeclineOwnershipOffer_OpenOffer_NotifiesAllActiveMembers(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var recipient = await SyncTestDevice.SignInAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var recipientId = await SharingSteps.AddMemberAsync(Api, owner, recipient, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var actor = operation == "withdraw" ? owner : recipient;
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        using (var response = operation == "withdraw" ? await owner.WithdrawOwnershipOfferAsync(boardId) : await recipient.DeclineOwnershipOfferAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        }

        var nudge = await ReadMembershipNudgeAsync(recorder, actor);
        AssertAccounts([owner.AccountId, recipient.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task AcceptOwnershipOffer_OpenOffer_NotifiesAllActiveMembers()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var recipient = await SyncTestDevice.SignInAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var recipientId = await SharingSteps.AddMemberAsync(Api, owner, recipient, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        await recipient.AcceptOwnershipOfferValidAsync(boardId);

        var nudge = await ReadMembershipNudgeAsync(recorder, recipient);
        AssertAccounts([owner.AccountId, recipient.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task RemoveMember_RejectedOrRepeatedOperation_NotifiesNobody()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var removed = await SyncTestDevice.SignInAsync(Api);
        var remaining = await SyncTestDevice.SignInAsync(Api);
        var removedId = await SharingSteps.AddMemberAsync(Api, owner, removed, boardId);
        await SharingSteps.AddMemberAsync(Api, owner, remaining, boardId);
        var operationId = Guid.NewGuid();
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);
        await owner.RemoveMemberValidAsync(boardId, removedId, operationId);

        await owner.RemoveMemberValidAsync(boardId, removedId, operationId);
        using (var rejected = await owner.RemoveMemberAsync(boardId, Guid.NewGuid()))
        {
            await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound);
        }

        Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginAccountId == owner.AccountId));
    }

    [Fact]
    public async Task PutDisplayName_MemberOfSharedScope_NotifiesActiveMembersWithoutOrigin()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var recorder = await LiveNotificationRecorder.StartAsync(fixture.ConnectionString);

        using (var response = await member.SetDisplayNameAsync("Renamed member"))
        {
            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        }

        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(owner.AccountId)));
        Assert.Equal((LiveNotification.NudgeKind, (Guid?)null, (Guid?)null), (nudge.Kind, nudge.OriginAccountId, nudge.OriginDeviceId));
        AssertAccounts([owner.AccountId, member.AccountId], nudge);
    }

    [Fact]
    public async Task CleanupRun_ExpiredTombstoneRemoved_NotifiesNobody()
    {
        var connectionString = fixture.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var noteId = Guid.NewGuid();
        var now = api.TimeProvider.GetUtcNow();
        await device.ApplyAllAsync(device.CreateNote(noteId, now, "note"), device.DeleteNote(noteId, now));
        api.TimeProvider.Advance(TimeSpan.FromDays(47));
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

        Assert.NotEqual(0, (await SharedScopeQueries.ReadScopeAsync(api, device.PersonalScopeId))!.TombstoneFloor);
        Assert.Empty(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(device.AccountId)));
    }

    [Theory]
    [InlineData("")]
    [InlineData("nudge")]
    [InlineData("nudge - -")]
    [InlineData("nudge - - not-a-guid")]
    [InlineData("nudge - - 6f9619ff8b86d011b42d00c04fc964ff extra")]
    [InlineData("nudge - - 6f9619ff-8b86-d011-b42d-00c04fc964ff")]
    [InlineData("nudge x - 6f9619ff8b86d011b42d00c04fc964ff")]
    [InlineData("nudge - 6f9619ff - 6f9619ff8b86d011b42d00c04fc964ff")]
    [InlineData("nudge  - - 6f9619ff8b86d011b42d00c04fc964ff")]
    [InlineData("NUDGE - - 6f9619ff8b86d011b42d00c04fc964ff")]
    [InlineData("gone")]
    [InlineData("gone not-a-guid")]
    [InlineData("gone 6f9619ff8b86d011b42d00c04fc964ff 6f9619ff8b86d011b42d00c04fc964ff")]
    [InlineData("probe 6f9619ff8b86d011b42d00c04fc964ff")]
    [InlineData("probe 6f9619ff8b86d011b42d00c04fc964ff not-a-guid")]
    [InlineData("unknown 6f9619ff8b86d011b42d00c04fc964ff")]
    public void TryParse_MalformedPayload_ReturnsFalse(string payload)
    {
        var parsed = SyncLiveNotifications.TryParse(payload, out var message);

        Assert.Equal((false, null), (parsed, message));
    }

    private static async Task<LiveNotification> ReadMembershipNudgeAsync(LiveNotificationRecorder recorder, SyncTestDevice actor)
    {
        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.OriginAccountId == actor.AccountId));
        Assert.Equal((LiveNotification.NudgeKind, (Guid?)null), (nudge.Kind, nudge.OriginDeviceId));
        return nudge;
    }

    private static void AssertAccounts(IEnumerable<Guid> expected, LiveNotification notification) =>
        Assert.Equal(expected.Order(), notification.AccountIds.Order());
}
