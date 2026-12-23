using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Sync.Accounts;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncAccountAccessTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private static readonly TestAccountAccess Nothing = new(MayWrite: false, MayShare: false, MayTakeOverOwnership: false);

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
