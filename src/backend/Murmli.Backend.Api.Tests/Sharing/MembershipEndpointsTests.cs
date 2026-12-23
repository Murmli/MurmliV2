using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Protocol;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Sharing;

public class MembershipEndpointsTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    [Theory]
    [InlineData("remove")]
    [InlineData("leave")]
    [InlineData("endSharing")]
    public async Task EndOfMembership_ByOperation_ReportsRemovedToAffectedAndOnlyMemberChangesToOthers(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var bystander = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var bystanderId = await SharingSteps.AddMemberAsync(fixture.Api, owner, bystander, boardId);
        await member.ApplyAllAsync(member.CreateCard(boardId, Guid.NewGuid(), fixture.Api.TimeProvider.GetUtcNow(), "card"));
        var ownerOtherDevice = owner.OtherDevice();
        await ownerOtherDevice.SyncAllAsync();
        await bystander.SyncAllAsync();
        var version = await ReadVersionAsync(boardId);

        await EndMembershipAsync(operation, owner, member, boardId, memberId);

        Assert.Equal(version + 1, await ReadVersionAsync(boardId));
        AssertRemoved(await member.SyncAllAsync(), boardId, removedByOwnAccount: operation == "leave");
        var formerMember = new SyncMember(memberId, member.DisplayName, "member", "former", IsOwn: false, OwnershipOffered: false);
        var ownerBlock = AssertOnlyMembersChanged(await ownerOtherDevice.SyncAllAsync(), boardId);
        Assert.Contains(formerMember, ownerBlock.Members);
        if (operation == "endSharing")
        {
            AssertRemoved(await bystander.SyncAllAsync(), boardId, removedByOwnAccount: false);
            Assert.DoesNotContain(ownerBlock.Members, ownerBlockMember => ownerBlockMember.MemberId == bystanderId);
        }
        else
        {
            var bystanderBlock = AssertOnlyMembersChanged(await bystander.SyncAllAsync(), boardId);
            Assert.Contains(formerMember, bystanderBlock.Members);
            Assert.Contains(new SyncMember(bystanderId, bystander.DisplayName, "member", "active", IsOwn: true, OwnershipOffered: false), bystanderBlock.Members);
        }
    }

    [Fact]
    public async Task Leave_OwnAccount_EveryDeviceReportsRemovedByOwnAccount()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var memberOtherDevice = member.OtherDevice();
        await member.SyncAllAsync();
        await memberOtherDevice.SyncAllAsync();
        var operationId = Guid.NewGuid();
        await member.LeaveValidAsync(boardId, operationId);
        var lateCreate = memberOtherDevice.CreateCard(boardId, Guid.NewGuid(), fixture.Api.TimeProvider.GetUtcNow(), "late");

        var leavingDeviceResponse = await member.SyncAllAsync();
        var otherDeviceResponse = await memberOtherDevice.SyncAllAsync(lateCreate);

        AssertRemoved(leavingDeviceResponse, boardId, removedByOwnAccount: true);
        AssertRemoved(otherDeviceResponse, boardId, removedByOwnAccount: true);
        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(lateCreate), "rejected", "noAccess"), Assert.Single(otherDeviceResponse.Results));
        // The leaving device repeats the request whose answer it never saw
        await member.LeaveValidAsync(boardId, operationId);
    }

    [Fact]
    public async Task Remove_ByOwner_EachDeviceReportsOnceNotByOwnAccount()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var memberOtherDevice = member.OtherDevice();
        await member.SyncAllAsync();
        await memberOtherDevice.SyncAllAsync();

        await owner.RemoveMemberValidAsync(boardId, memberId);

        foreach (var device in new[] { member, memberOtherDevice })
        {
            AssertRemoved(await device.SyncAllAsync(), boardId, removedByOwnAccount: false);
            var nextResponse = await device.SyncAllAsync();
            Assert.Empty(nextResponse.RemovedScopes);
            Assert.DoesNotContain(nextResponse.Scopes, block => block.ScopeId == boardId);
        }
    }

    [Fact]
    public async Task LeaveRejoinRemove_ReportsNotByOwnAccount()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await member.SyncAllAsync();
        await member.LeaveValidAsync(boardId);
        AssertRemoved(await member.SyncAllAsync(), boardId, removedByOwnAccount: true);
        var rejoinedId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        Assert.Contains((await member.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);

        await owner.RemoveMemberValidAsync(boardId, rejoinedId);

        AssertRemoved(await member.SyncAllAsync(), boardId, removedByOwnAccount: false);
    }

    [Fact]
    public async Task RemoveRejoinLeave_ReportsByOwnAccount()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await member.SyncAllAsync();
        await owner.RemoveMemberValidAsync(boardId, memberId);
        AssertRemoved(await member.SyncAllAsync(), boardId, removedByOwnAccount: false);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        Assert.Contains((await member.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);

        await member.LeaveValidAsync(boardId);

        AssertRemoved(await member.SyncAllAsync(), boardId, removedByOwnAccount: true);
    }

    [Fact]
    public async Task LeaveThenOwnerDeletesScope_ReportsByOwnAccount()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await member.SyncAllAsync();
        await member.LeaveValidAsync(boardId);

        await owner.ApplyAllAsync(owner.DeleteBoard(boardId, fixture.Api.TimeProvider.GetUtcNow()));

        Assert.Null(await SharedScopeQueries.ReadScopeAsync(fixture.Api, boardId));
        AssertRemoved(await member.SyncAllAsync(), boardId, removedByOwnAccount: true);
    }

    [Fact]
    public async Task Remove_LateCommandOfRemovedMember_RejectedNoAccessAndScopeRemoved()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await member.SyncAllAsync();
        await owner.RemoveMemberValidAsync(boardId, memberId);
        var lateCreate = member.CreateCard(boardId, Guid.NewGuid(), fixture.Api.TimeProvider.GetUtcNow(), "late");

        var response = await member.SyncAllAsync(lateCreate);

        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(lateCreate), "rejected", "noAccess"), Assert.Single(response.Results));
        AssertRemoved(response, boardId, removedByOwnAccount: false);
        Assert.Equal(0, await SharedScopeQueries.CountCardsAsync(fixture.Api, boardId));
    }

    [Theory]
    [InlineData("remove")]
    [InlineData("endSharing")]
    public async Task OwnerOnlyOperation_ByMember_ReturnsNotScopeOwner(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var otherMember = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var otherMemberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, otherMember, boardId);
        await owner.CreateValidInvitationAsync(boardId);
        var version = await ReadVersionAsync(boardId);
        var entries = await ReadEntrySummariesAsync(boardId);

        using var response = operation == "remove"
            ? await member.RemoveMemberAsync(boardId, otherMemberId)
            : await member.EndSharingAsync(boardId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.NotScopeOwner);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(entries, await ReadEntrySummariesAsync(boardId));
        Assert.All(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId), invitation => Assert.Null(invitation.EndedAt));
    }

    [Theory]
    [InlineData("remove", "stranger")]
    [InlineData("remove", "personalScope")]
    [InlineData("remove", "unknownScope")]
    [InlineData("leave", "stranger")]
    [InlineData("leave", "personalScope")]
    [InlineData("leave", "unknownScope")]
    [InlineData("endSharing", "stranger")]
    [InlineData("endSharing", "personalScope")]
    [InlineData("endSharing", "unknownScope")]
    public async Task MembershipOperation_ByStrangerOrOnPersonalOrUnknownScope_ReturnsScopeNotFound(string operation, string target)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var (device, scopeId) = target switch
        {
            "stranger" => (await SyncTestDevice.SignInAsync(fixture.Api), boardId),
            "personalScope" => (owner, owner.PersonalScopeId),
            "unknownScope" => (owner, Guid.NewGuid()),
            _ => throw new ArgumentOutOfRangeException(nameof(target), target, "The theory has no target with this name."),
        };
        var version = await ReadVersionAsync(boardId);

        using var response = operation switch
        {
            "remove" => await device.RemoveMemberAsync(scopeId, memberId),
            "leave" => await device.LeaveAsync(scopeId),
            "endSharing" => await device.EndSharingAsync(scopeId),
            _ => throw new ArgumentOutOfRangeException(nameof(operation), operation, "The theory has no operation with this name."),
        };

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.ScopeNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(SyncMemberState.Active, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.Id == memberId).State);
    }

    [Fact]
    public async Task Leave_ByOwner_ReturnsOwnerCannotLeaveAndKeepsVersion()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var version = await ReadVersionAsync(boardId);
        var entries = await ReadEntrySummariesAsync(boardId);
        var operationId = Guid.NewGuid();

        using var response = await owner.LeaveAsync(boardId, operationId);
        using var repeated = await owner.LeaveAsync(boardId, operationId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.OwnerCannotLeave);
        await SyncTestDevice.AssertProblemAsync(repeated, HttpStatusCode.Conflict, TestProblemTypes.OwnerCannotLeave);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(entries, await ReadEntrySummariesAsync(boardId));
        var stored = Assert.Single(
            await TestNoteQueries.ReadProcessedCommandsAsync(fixture.Api, owner.AccountId),
            command => command.CommandId == operationId
        );
        Assert.Equal(("leave", SyncResultStatus.Rejected, "ownerCannotLeave"), (stored.Kind, stored.Status, stored.Reason));
    }

    [Theory]
    [InlineData("remove")]
    [InlineData("endSharing")]
    [InlineData("rootDelete")]
    public async Task RemoveEndSharingOrRootDelete_EndOpenInvitations(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);
        var now = fixture.Api.TimeProvider.GetUtcNow();

        switch (operation)
        {
            case "remove":
                await owner.RemoveMemberValidAsync(boardId, memberId);
                break;
            case "endSharing":
                using (var response = await owner.EndSharingAsync(boardId))
                {
                    Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
                }

                break;
            case "rootDelete":
                await owner.ApplyAllAsync(owner.DeleteBoard(boardId, now));
                break;
            default:
                throw new ArgumentOutOfRangeException(nameof(operation), operation, "The theory has no operation with this name.");
        }

        var invitations = await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId);
        if (operation == "rootDelete")
        {
            Assert.Empty(invitations);
        }
        else
        {
            Assert.Equal(2, invitations.Count);
            Assert.All(invitations, stored => Assert.Equal<DateTimeOffset?>(now, stored.EndedAt));
        }

        using var join = await joiner.JoinAsync(invitation.GetSecret());
        await SyncTestDevice.AssertProblemAsync(join, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
    }

    [Fact]
    public async Task EndSharing_WithoutMembers_EndsInvitationsAndKeepsVersion()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        await owner.CreateValidInvitationAsync(boardId);
        var version = await ReadVersionAsync(boardId);
        var now = fixture.Api.TimeProvider.GetUtcNow();

        using var response = await owner.EndSharingAsync(boardId);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal<DateTimeOffset?>(now, Assert.Single(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId)).EndedAt);
    }

    [Fact]
    public async Task Leave_ByMember_KeepsOpenInvitations()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var joiner = await SyncTestDevice.SignInAsync(fixture.Api);

        await member.LeaveValidAsync(boardId);

        Assert.All(await SharedScopeQueries.ReadInvitationsAsync(fixture.Api, boardId), stored => Assert.Null(stored.EndedAt));
        Assert.Equal(boardId, await joiner.JoinValidAsync(invitation.GetSecret()));
    }

    [Fact]
    public async Task Remove_SameOperationIdAfterRejoin_ReturnsFirstResultWithoutEffect()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await member.ApplyAllAsync(member.CreateCard(boardId, Guid.NewGuid(), fixture.Api.TimeProvider.GetUtcNow(), "card"));
        var operationId = Guid.NewGuid();
        await owner.RemoveMemberValidAsync(boardId, memberId, operationId);
        Assert.Equal(memberId, await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId));
        var version = await ReadVersionAsync(boardId);

        await owner.RemoveMemberValidAsync(boardId, memberId, operationId);

        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(SyncMemberState.Active, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.Id == memberId).State);
    }

    [Fact]
    public async Task Operation_SameIdForOtherOperation_ReturnsInvalidRequest()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var (secondOwner, secondBoardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var secondMemberId = await SharingSteps.AddMemberAsync(fixture.Api, secondOwner, member, secondBoardId);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var operationId = Guid.NewGuid();
        await member.LeaveValidAsync(boardId, operationId);

        using var otherScope = await member.LeaveAsync(secondBoardId, operationId);
        using var otherKind = await member.JoinAsync(invitation.GetSecret(), operationId);

        await SyncTestDevice.AssertProblemAsync(otherScope, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await SyncTestDevice.AssertProblemAsync(otherKind, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(
            SyncMemberState.Active,
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, secondBoardId), entry => entry.Id == secondMemberId).State
        );
        Assert.DoesNotContain(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.AccountId == member.AccountId);
    }

    [Fact]
    public async Task Operation_SameIdForOtherMemberScopeOrKind_ReturnsInvalidRequest()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        var secondMemberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, await SyncTestDevice.SignInAsync(fixture.Api), boardId);
        var operationId = Guid.NewGuid();
        await owner.RemoveMemberValidAsync(boardId, memberId, operationId);
        var version = await ReadVersionAsync(boardId);

        using var otherMember = await owner.RemoveMemberAsync(boardId, secondMemberId, operationId);
        using var otherScope = await owner.RemoveMemberAsync(Guid.NewGuid(), memberId, operationId);
        using var otherKind = await owner.OfferOwnershipAsync(boardId, memberId, operationId);

        await SyncTestDevice.AssertProblemAsync(otherMember, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await SyncTestDevice.AssertProblemAsync(otherScope, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await SyncTestDevice.AssertProblemAsync(otherKind, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Contains(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.Id == secondMemberId);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Remove_CommitAnswerLost_AppliesOnce(bool commitReachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = commitReachesDatabase };
        await using var api = await ApiHost.StartAsync(
            fixture.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            testDataTypes: true,
            configureServices: services => services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(commits))
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var memberId = await SharingSteps.AddMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
        var version = (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version;
        commits.CommitsUntilLoss = 1;

        await owner.RemoveMemberValidAsync(boardId, memberId);

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal(version + 1, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version);
        Assert.DoesNotContain(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == memberId);
    }

    [Theory]
    [InlineData("remove")]
    [InlineData("leave")]
    [InlineData("endSharing")]
    public async Task MembershipOperation_WithoutOperationId_ReturnsInvalidRequest(string operation)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var (device, method, path) = operation switch
        {
            "remove" => (owner, HttpMethod.Delete, $"/v1/scopes/{boardId}/members/{memberId}"),
            "leave" => (member, HttpMethod.Post, $"/v1/scopes/{boardId}/leave"),
            "endSharing" => (owner, HttpMethod.Post, $"/v1/scopes/{boardId}/end-sharing"),
            _ => throw new ArgumentOutOfRangeException(nameof(operation), operation, "The theory has no operation with this name."),
        };

        using var response = await device.SendOperationAsync(method, path, operationIdHeader: null);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Equal(SyncMemberState.Active, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.Id == memberId).State);
    }

    [Fact]
    public async Task Leave_WithRecords_KeepsFormerEntryWithLastNameAndRejoinReactivatesIt()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        await SetDisplayNameAsync(member, "Anna");
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        var cardId = Guid.NewGuid();
        await member.ApplyAllAsync(member.CreateCard(boardId, cardId, fixture.Api.TimeProvider.GetUtcNow(), "card"));

        await member.LeaveValidAsync(boardId);
        await SetDisplayNameAsync(member, "Berta");

        var entry = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.Id == memberId);
        Assert.Equal(("Anna", SyncMemberState.Former), (entry.Name, entry.State));
        var ownerBlock = Assert.Single((await owner.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
        var card = Assert.Single(ownerBlock.Records, record => record.Id == cardId);
        Assert.Equal(memberId, card.Fields.GetProperty("changedBy").GetGuid());
        Assert.Contains(new SyncMember(memberId, "Anna", "member", "former", IsOwn: false, OwnershipOffered: false), ownerBlock.Members);

        Assert.Equal(memberId, await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId));

        Assert.Contains(
            new SyncMember(memberId, "Berta", "member", "active", IsOwn: false, OwnershipOffered: false),
            Assert.Single((await owner.SyncAllAsync()).Scopes, block => block.ScopeId == boardId).Members
        );
    }

    [Fact]
    public async Task Leave_WithoutRecords_RemovesEntryImmediately()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await owner.SyncAllAsync();
        var version = await ReadVersionAsync(boardId);

        await member.LeaveValidAsync(boardId);

        Assert.Equal(version + 1, await ReadVersionAsync(boardId));
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId)).AccountId);
        var ownerBlock = AssertOnlyMembersChanged(await owner.SyncAllAsync(), boardId);
        Assert.DoesNotContain(ownerBlock.Members, ownerBlockMember => ownerBlockMember.MemberId == memberId);
    }

    [Theory]
    [InlineData("unknown")]
    [InlineData("former")]
    [InlineData("owner")]
    public async Task Remove_UnknownOrFormerMember_ReturnsMemberNotFound(string target)
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(fixture.Api);
        var member = await SyncTestDevice.SignInAsync(fixture.Api);
        var memberId = await SharingSteps.AddMemberAsync(fixture.Api, owner, member, boardId);
        await member.ApplyAllAsync(member.CreateCard(boardId, Guid.NewGuid(), fixture.Api.TimeProvider.GetUtcNow(), "card"));
        await member.LeaveValidAsync(boardId);
        var targetId = target switch
        {
            "unknown" => Guid.NewGuid(),
            "former" => memberId,
            "owner" => Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, boardId), entry => entry.AccountId == owner.AccountId).Id,
            _ => throw new ArgumentOutOfRangeException(nameof(target), target, "The theory has no target with this name."),
        };
        var version = await ReadVersionAsync(boardId);
        var entries = await ReadEntrySummariesAsync(boardId);

        using var response = await owner.RemoveMemberAsync(boardId, targetId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.NotFound, TestProblemTypes.MemberNotFound);
        Assert.Equal(version, await ReadVersionAsync(boardId));
        Assert.Equal(entries, await ReadEntrySummariesAsync(boardId));
    }

    [Fact]
    public async Task Leave_ScopeLockedPastTimeout_ReturnsServiceUnavailableAndRetrySucceeds()
    {
        var connectionString = fixture.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await SharingSteps.AddMemberAsync(api, owner, member, boardId);
        var operationId = Guid.NewGuid();
        await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(boardId))
        {
            using var locked = await member.LeaveAsync(boardId, operationId);

            await SyncTestDevice.AssertProblemAsync(locked, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        Assert.Equal(SyncMemberState.Active, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == memberId).State);

        await member.LeaveValidAsync(boardId, operationId);

        Assert.DoesNotContain(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == memberId);
    }

    [Fact]
    public async Task MembershipOperations_RejectedAppliedAndRepeated_LogOnlyFirstRejection()
    {
        var logRecords = new List<LogRecord>();
        SyncTestDevice owner;
        Guid boardId;
        var operationId = Guid.NewGuid();
        await using (var api = await ApiHost.StartAsync(fixture.CreateDatabaseConnectionString(), logRecords: logRecords, testDataTypes: true))
        {
            (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
            var member = await SyncTestDevice.SignInAsync(api);
            var memberId = await SharingSteps.AddMemberAsync(api, owner, member, boardId);
            using (var rejected = await owner.LeaveAsync(boardId, operationId))
            {
                await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.Conflict, TestProblemTypes.OwnerCannotLeave);
            }

            using (var repeated = await owner.LeaveAsync(boardId, operationId))
            {
                await SyncTestDevice.AssertProblemAsync(repeated, HttpStatusCode.Conflict, TestProblemTypes.OwnerCannotLeave);
            }

            await owner.RemoveMemberValidAsync(boardId, memberId);
        }

        var logRecord = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SyncMembershipOperationRejected");
        Assert.Equal((3011, LogLevel.Information), (logRecord.EventId.Id, logRecord.LogLevel));
        var attributes = logRecord.Attributes!.ToDictionary();
        Assert.Equal(operationId, attributes["OperationId"]);
        Assert.Equal("leave", attributes["OperationKind"]);
        Assert.Equal(boardId, attributes["ScopeId"]);
        Assert.Equal("ownerCannotLeave", attributes["Reason"]);
        Assert.Equal(owner.AccountId, TestTelemetry.FindUserId(logRecord));
    }

    private static async Task EndMembershipAsync(string operation, SyncTestDevice owner, SyncTestDevice member, Guid boardId, Guid memberId)
    {
        using var response = operation switch
        {
            "remove" => await owner.RemoveMemberAsync(boardId, memberId),
            "leave" => await member.LeaveAsync(boardId),
            "endSharing" => await owner.EndSharingAsync(boardId),
            _ => throw new ArgumentOutOfRangeException(nameof(operation), operation, "The theory has no operation with this name."),
        };
        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
    }

    private static void AssertRemoved(SyncResponse response, Guid scopeId, bool removedByOwnAccount)
    {
        Assert.DoesNotContain(response.Scopes, block => block.ScopeId == scopeId);
        Assert.Equal(new SyncRemovedScope(scopeId, removedByOwnAccount), Assert.Single(response.RemovedScopes));
    }

    private static SyncScopeBlock AssertOnlyMembersChanged(SyncResponse response, Guid scopeId)
    {
        var block = Assert.Single(response.Scopes, block => block.ScopeId == scopeId);
        Assert.False(block.FullState);
        Assert.Empty(block.Records);
        Assert.Empty(block.DeletedRecords);
        return block;
    }

    private static async Task SetDisplayNameAsync(SyncTestDevice device, string displayName)
    {
        using var response = await device.SetDisplayNameAsync(displayName);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    private async Task<long?> ReadVersionAsync(Guid scopeId) => (await SharedScopeQueries.ReadScopeAsync(fixture.Api, scopeId))?.Version;

    private async Task<List<(Guid Id, string Name, string Role, string State)>> ReadEntrySummariesAsync(Guid scopeId) =>
        [
            .. (await SharedScopeQueries.ReadMemberEntriesAsync(fixture.Api, scopeId)).Select(entry =>
                (entry.Id, entry.Name, entry.Role, entry.State.Key)
            ),
        ];
}
