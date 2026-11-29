using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Accounts;

public class AccountProfileTypeTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    [Fact]
    public async Task Sync_FirstSync_DeliversUnconfirmedProfileWithAccountName()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);

        var response = await SyncProfileAsync(device);

        var record = Assert.Single(Assert.Single(response.Scopes).Records);
        Assert.Equal(
            (SyncTestDevice.AccountProfileDataType, device.PersonalScopeId, UnconfirmedProfileJson(device.DisplayName)),
            (record.DataType, record.Id, record.Fields.GetRawText())
        );
    }

    [Fact]
    public async Task Sync_FirstSyncOfAccountWithoutName_DeliversAssignedProfile()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);
        await new DatabaseAdministration(fixture.ConnectionString).ClearDisplayNameAsync(device.AccountId);

        var response = await SyncProfileAsync(device);

        var user = await fixture.Api.GetUserAsync(device.AuthUserId);
        var record = Assert.Single(Assert.Single(response.Scopes).Records);
        Assert.Equal(UnconfirmedProfileJson(user.DisplayName), record.Fields.GetRawText());
    }

    [Fact]
    public async Task Sync_DeviceSetFieldsOnProfile_RejectedInvalid()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);
        await SyncProfileAsync(device);
        var setFields = device.CreateCommand(
            "setFields",
            SyncTestDevice.AccountProfileDataType,
            device.PersonalScopeId,
            device.PersonalScopeId,
            fixture.Api.TimeProvider.GetUtcNow(),
            new JsonObject { ["displayName"] = "Alice", ["displayNameConfirmed"] = true }
        );

        var response = await SyncProfileAsync(device, setFields);

        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(setFields), "rejected", "invalid"), Assert.Single(response.Results));
        var record = Assert.Single(Assert.Single((await SyncProfileAsync(device.OtherDevice())).Scopes).Records);
        Assert.Equal(UnconfirmedProfileJson(device.DisplayName), record.Fields.GetRawText());
    }

    private static string UnconfirmedProfileJson(string displayName) =>
        $$"""{"displayName":"{{displayName}}","displayNameConfirmed":false}""";

    private static Task<SyncResponse> SyncProfileAsync(SyncTestDevice device, params JsonObject[] commands) =>
        device.SyncAsync([SyncTestDevice.AccountProfileDataType], commands);
}
