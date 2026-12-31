using System.Net;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.Accounts;

public class AccountLockTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AccountSettingsDataType = "accountSettings";

    private static readonly string[] DataTypes =
    [
        .. SyncTestDevice.ShoppingDataTypes,
        AccountSettingsDataType,
        SyncTestDevice.AccountStatusDataType,
    ];

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task Sync_AccountLocked_KeepsReadingButChangesNothingExceptDeletingAnOwnList()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, ownListId, ownItemId) = await ItemRefinementSteps.CreateRawItemAsync(api);
        var other = await SignInPayerAsync(api);
        var otherListId = await CreateListAsync(api, other);
        await SharingSteps.AddMemberAsync(api, other, device, otherListId);
        await device.SyncAsync(DataTypes, []);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        var now = api.TimeProvider.GetUtcNow();
        var otherItemId = Guid.NewGuid();
        await other.SyncShoppingAsync(other.CreateItem(otherListId, otherItemId, now, SyncTestDevice.ItemFields("milk")));

        var response = await device.SyncAsync(
            DataTypes,
            [
                device.CreateList(Guid.NewGuid(), now, "new"),
                device.CreateItem(ownListId, Guid.NewGuid(), now, SyncTestDevice.ItemFields("new")),
                device.SetItemFields(ownListId, ownItemId, now, new JsonObject { ["checked"] = true }),
                device.DeleteItem(ownListId, ownItemId, now),
                device.SetItemFields(otherListId, otherItemId, now, new JsonObject { ["checked"] = true }),
                device.CreateCommand(
                    "create",
                    AccountSettingsDataType,
                    device.PersonalScopeId,
                    device.PersonalScopeId,
                    now,
                    new JsonObject { ["sendErrorReports"] = true }
                ),
                device.DeleteList(ownListId, now),
            ]
        );

        Assert.Equal(
            [.. Enumerable.Repeat(("rejected", (string?)"accountMayNotWrite"), 6), ("applied", null)],
            response.Results.Select(result => (result.Status, result.Reason))
        );
        Assert.Contains(
            Assert.Single(response.Scopes, scope => scope.ScopeId == otherListId).Records,
            record => record.Id == otherItemId && !record.Fields.GetProperty("checked").GetBoolean()
        );
    }

    [Fact]
    public async Task Sync_LockLifted_AppliesNewCommandsAndKeepsTheRejectionOfEarlierOnes()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        var rejected = device.CreateList(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "rejected");
        await device.SyncShoppingAsync(rejected);

        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        var results = (
            await device.SyncShoppingAsync(rejected, device.CreateList(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "applied"))
        ).Results;

        Assert.Equal(
            [("alreadyProcessed", "rejected", "accountMayNotWrite"), ("applied", null, null)],
            results.Select(result => (result.Status, result.Original?.Status, result.Original?.Reason))
        );
    }

    [Fact]
    public async Task Join_AccountLocked_IsRejectedUntilTheLockIsLifted()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var owner = await SignInPayerAsync(api);
        var listId = await CreateListAsync(api, owner);
        var secret = (await owner.CreateValidInvitationAsync(listId)).GetSecret();
        var device = await SyncTestDevice.SignInAsync(api);
        var operationId = Guid.NewGuid();
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await device.PreviewValidInvitationAsync(secret);
        await device.JoinAsync(secret, operationId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountLocked);

        Assert.False(await IsInListAsync(api, device, listId));
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        await device.JoinAsync(secret, operationId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountLocked);
        await device.JoinValidAsync(secret);
        Assert.True(await IsInListAsync(api, device, listId));
    }

    [Fact]
    public async Task AcceptOffer_AccountLocked_LeavesTheOfferOpen()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (payer, members) = await SignInSharedAsync(api, memberCount: 1);
        var listId = await CreateListAsync(api, payer);
        await payer.OfferListValidAsync(listId);
        await admin.ChangeAccountLockAsync(members[0].AccountId, isLocked: true).SucceedAsync();

        await members[0].AcceptOfferAsync(listId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountLocked);

        Assert.False(await IsInListAsync(api, members[0], listId));
        await admin.ChangeAccountLockAsync(members[0].AccountId, isLocked: false).SucceedAsync();
        Assert.Equal(listId, Assert.Single((await members[0].ReadSharedSubscriptionAsync()).Offers).ScopeId);
        await members[0].AcceptOfferAsync(listId).SucceedAsync();
    }

    [Fact]
    public async Task SetDisplayName_AccountLocked_OnlyConfirmsTheUnchangedName()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await device.SetDisplayNameAsync("Anna").FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountLocked);
        await device.SetDisplayNameAsync(device.DisplayName).SucceedAsync();

        var user = await api.GetUserAsync(device.AuthUserId);
        Assert.Equal((device.DisplayName, true), (user.DisplayName, user.DisplayNameConfirmed));
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        await device.SetDisplayNameAsync("Anna").SucceedAsync();
    }

    [Theory]
    [InlineData("join")]
    [InlineData("displayName")]
    public async Task Request_AccountLockedWhileItWaits_IsRejected(string request)
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var owner = await SignInPayerAsync(api);
        var listId = await CreateListAsync(api, owner);
        var secret = (await owner.CreateValidInvitationAsync(listId)).GetSecret();
        var device = await SyncTestDevice.SignInAsync(api);
        Task<HttpResponseMessage> response;
        await using (await Administration.LockScopeRowAsync(device.PersonalScopeId))
        {
            response = request == "join" ? device.JoinAsync(secret) : device.SetDisplayNameAsync("Anna");
            await Administration.WaitForLockWaitersAsync(1);
            await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();
        }

        await response.FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountLocked);

        Assert.False(await IsInListAsync(api, device, listId));
        Assert.Equal(device.DisplayName, (await api.GetUserAsync(device.AuthUserId)).DisplayName);
    }

    [Fact]
    public async Task ShareAndTakeOverOwnership_AccountLocked_AreRejectedUntilTheLockIsLifted()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var (device, _) = await SignInSharedAsync(api, memberCount: 1);
        var owner = await SignInPayerAsync(api);
        var ownListId = await CreateListAsync(api, device);
        var offeredListId = await CreateListAsync(api, owner);
        await owner.OfferOwnershipValidAsync(offeredListId, await SharingSteps.AddMemberAsync(api, owner, device, offeredListId));
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await device.CreateInvitationAsync(ownListId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotShare);
        await device.OfferListAsync(ownListId).FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotShare);
        await device
            .AcceptOwnershipOfferAsync(offeredListId)
            .FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountMayNotTakeOverOwnership);

        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        await device.CreateValidInvitationAsync(ownListId);
        await device.OfferListValidAsync(ownListId);
        await device.AcceptOwnershipOfferValidAsync(offeredListId);
    }

    [Fact]
    public async Task Lists_AccountLocked_CanStillBeGivenUpAndTheAccountDeleted()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SignInPayerAsync(api);
        var other = await SignInPayerAsync(api);
        var ownListId = await CreateListAsync(api, device);
        var givenListId = await CreateListAsync(api, device);
        var foreignListId = await CreateListAsync(api, other);
        var invitation = await device.CreateValidInvitationAsync(ownListId);
        var memberIdInOwnList = await SharingSteps.AddMemberAsync(api, device, other, ownListId);
        var memberIdInGivenList = await SharingSteps.AddMemberAsync(api, device, other, givenListId);
        await other.OfferOwnershipValidAsync(foreignListId, await SharingSteps.AddMemberAsync(api, other, device, foreignListId));
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        await device.RevokeInvitationAsync(ownListId, invitation.InvitationId).SucceedAsync();
        await device.RemoveMemberValidAsync(ownListId, memberIdInOwnList);
        await device.EndSharingAsync(ownListId).SucceedAsync();
        await device.DeclineOwnershipOfferAsync(foreignListId).SucceedAsync();
        await device.LeaveValidAsync(foreignListId);
        await device.OfferOwnershipValidAsync(givenListId, memberIdInGivenList);
        await device.WithdrawOwnershipOfferAsync(givenListId).SucceedAsync();
        await device.OfferOwnershipValidAsync(givenListId, memberIdInGivenList);
        await other.AcceptOwnershipOfferValidAsync(givenListId);
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(device.AuthUserId));

        Assert.Equal(other.AccountId, (await SharedScopeQueries.ReadScopeAsync(api, givenListId))?.OwnerAccountId);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, ownListId));
    }

    [Fact]
    public async Task SharedList_OwnerLocked_StaysOpenForItsMembersAndEarlierInvitations()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var owner = await SignInPayerAsync(api);
        var listId = await CreateListAsync(api, owner);
        var secret = (await owner.CreateValidInvitationAsync(listId)).GetSecret();
        var member = await SyncTestDevice.SignInAsync(api);
        await member.JoinValidAsync(secret);
        await admin.ChangeAccountLockAsync(owner.AccountId, isLocked: true).SucceedAsync();

        var response = await member.SyncShoppingAsync(
            member.CreateItem(listId, Guid.NewGuid(), api.TimeProvider.GetUtcNow(), SyncTestDevice.ItemFields("milk"))
        );
        var laterMember = await SyncTestDevice.SignInAsync(api);
        await laterMember.JoinValidAsync(secret);

        Assert.Equal("applied", Assert.Single(response.Results).Status);
        // The lock says nothing about a list the account is already in
        await admin.ChangeAccountLockAsync(member.AccountId, isLocked: true).SucceedAsync();
        await member.JoinValidAsync(secret);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Lock_TogetherWithARefundLock_LeavesTheOtherOne(bool isRefundLockLifted)
    {
        await using var api = await StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var device = await SyncTestDevice.SignInAsync(api);
        await LockAfterRefundAsync(api, device);
        await admin.ChangeAccountLockAsync(device.AccountId, isLocked: true).SucceedAsync();

        if (isRefundLockLifted)
        {
            await RenewSubscriptionAsync(api, device);
        }
        else
        {
            await admin.ChangeAccountLockAsync(device.AccountId, isLocked: false).SucceedAsync();
        }

        await device.SyncAsync(DataTypes, []);
        var status = await AccountStatusSteps.ReadStatusAsync(api, device.AccountId);
        Assert.Equal(
            (isRefundLockLifted ? "subscription" : "none", !isRefundLockLifted, isRefundLockLifted, false),
            (status?.Reason, status?.IsRefundLocked, status?.IsLocked, status?.MayWrite)
        );
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);
}
