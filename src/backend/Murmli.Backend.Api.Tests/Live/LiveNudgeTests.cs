using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Live;

public class LiveNudgeTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    // The default coalescing window of 500 ms plus a margin: a nudge sent at all arrives within it
    private static readonly TimeSpan NoNudgeWait = TimeSpan.FromSeconds(1.5);

    private static readonly TimeSpan EndTimeout = TimeSpan.FromSeconds(10);

    private ApiHost Api => fixture.Api;

    [Fact]
    public async Task Sync_ChangeInSharedScope_NudgesMembersAndOtherDevicesButNotTheSendingDevice()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await LiveSteps.WaitForEarlierNudgesAsync(Api);
        var ownerOtherDevice = owner.OtherDevice();
        await using var senderStream = await owner.OpenLiveAsync();
        await using var otherDeviceStream = await ownerOtherDevice.OpenLiveAsync();
        await using var memberWithSenderDeviceIdStream = await LiveStream.OpenAsync(Api.HttpClient, member.AuthUserId, owner.DeviceId);
        await Task.WhenAll(
            senderStream.ReadEventAsync("connected"),
            otherDeviceStream.ReadEventAsync("connected"),
            memberWithSenderDeviceIdStream.ReadEventAsync("connected")
        );

        await owner.ApplyAllAsync(owner.CreateCard(boardId, Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "milk"));

        Assert.Equal("", await otherDeviceStream.ReadEventAsync("changed"));
        Assert.Equal("", await memberWithSenderDeviceIdStream.ReadEventAsync("changed"));
        await ownerOtherDevice.ApplyAllAsync(ownerOtherDevice.CreateCard(boardId, Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "bread"));
        Assert.Equal("", await senderStream.ReadEventAsync("changed"));
        await senderStream.AssertNoEventAsync(NoNudgeWait);
    }

    [Fact]
    public async Task Sync_ChangeInPersonalScope_NudgesOnlyOwnDevices()
    {
        var device = await SyncTestDevice.SignInAsync(Api);
        var otherDevice = device.OtherDevice();
        var otherAccount = await SyncTestDevice.SignInAsync(Api);
        await LiveSteps.WaitForEarlierNudgesAsync(Api);
        await using var senderStream = await device.OpenLiveAsync();
        await using var otherDeviceStream = await otherDevice.OpenLiveAsync();
        await using var otherAccountStream = await otherAccount.OpenLiveAsync();
        await Task.WhenAll(senderStream.ReadEventAsync("connected"), otherDeviceStream.ReadEventAsync("connected"), otherAccountStream.ReadEventAsync("connected"));

        await device.ApplyAllAsync(device.CreateNote(Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "note"));

        Assert.Equal("", await otherDeviceStream.ReadEventAsync("changed"));
        await otherDevice.ApplyAllAsync(otherDevice.CreateNote(Guid.NewGuid(), Api.TimeProvider.GetUtcNow(), "contrast"));
        Assert.Equal("", await senderStream.ReadEventAsync("changed"));
        await Task.WhenAll(senderStream.AssertNoEventAsync(NoNudgeWait), otherAccountStream.AssertNoEventAsync(NoNudgeWait));
    }

    [Fact]
    public async Task RemoveMember_RemovedMember_IsNudged()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var memberId = await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var memberStream = await member.OpenLiveAsync();
        await memberStream.ReadEventAsync("connected");

        await owner.RemoveMemberValidAsync(boardId, memberId);

        Assert.Equal("", await memberStream.ReadEventAsync("changed"));
    }

    [Fact]
    public async Task RemoveMember_ActingAccountWithOpenConnections_NudgesAllItsDevices()
    {
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(Api);
        var member = await SyncTestDevice.SignInAsync(Api);
        var memberId = await SharingSteps.AddMemberAsync(Api, owner, member, boardId);
        await using var actingDeviceStream = await owner.OpenLiveAsync();
        await using var otherDeviceStream = await owner.OtherDevice().OpenLiveAsync();
        await Task.WhenAll(actingDeviceStream.ReadEventAsync("connected"), otherDeviceStream.ReadEventAsync("connected"));

        await owner.RemoveMemberValidAsync(boardId, memberId);

        Assert.Equal("", await actingDeviceStream.ReadEventAsync("changed"));
        Assert.Equal("", await otherDeviceStream.ReadEventAsync("changed"));
    }

    [Fact]
    public async Task DeleteMe_OpenConnection_AnnouncesZeroWindowAndEnds()
    {
        var device = await SyncTestDevice.SignInAsync(Api, firstSync: false);
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");

        Assert.Equal(HttpStatusCode.NoContent, await Api.DeleteMeAsync(device.AuthUserId));

        Assert.Equal("""{"reconnectWindowSeconds":0}""", await stream.ReadEventAsync("closing"));
        await stream.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
        using var reconnect = await device.SendLiveAsync(device.DeviceId.ToString());
        await SyncTestDevice.AssertProblemAsync(reconnect, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
    }

    [Fact]
    public async Task Sync_ManyChangesInQuickSuccession_DeliversCoalescedNudges()
    {
        var coalescingWindow = TimeSpan.FromSeconds(1);
        await using var api = await ApiHost.StartAsync(
            fixture.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Live:NudgeCoalescingWindow"] = "00:00:01" },
            testDataTypes: true
        );
        var device = await SyncTestDevice.SignInAsync(api);
        var writer = device.OtherDevice();
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");
        var writing = Stopwatch.StartNew();
        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "note 0"));
        Assert.Equal("", await stream.ReadEventAsync("changed"));

        for (var change = 1; change < 5; change++)
        {
            await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), $"note {change}"));
        }

        var maximumFurtherEvents = 1 + (int)Math.Ceiling(writing.Elapsed / coalescingWindow);
        Assert.Equal("", await stream.ReadEventAsync("changed", coalescingWindow + TimeSpan.FromSeconds(5)));
        Assert.InRange(1 + await stream.CountEventsAsync("changed", coalescingWindow + TimeSpan.FromSeconds(2)), 1, maximumFurtherEvents);
        await stream.AssertNoEventAsync(coalescingWindow + TimeSpan.FromSeconds(0.5));
    }

    [Fact]
    public async Task DeleteMe_WithinCoalescingWindow_KeepsHeartbeatsAndAnnouncesZeroWindow()
    {
        await using var api = await ApiHost.StartAsync(
            fixture.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Live:NudgeCoalescingWindow"] = "00:00:10", ["Sync:Live:HeartbeatSeconds"] = "1" },
            testDataTypes: true
        );
        var device = await SyncTestDevice.SignInAsync(api);
        var writer = device.OtherDevice();
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");
        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "note"));
        Assert.Equal("", await stream.ReadEventAsync("changed"));

        Assert.Equal("heartbeat", await stream.ReadCommentAsync(TimeSpan.FromSeconds(3)));
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(device.AuthUserId));

        Assert.Equal("""{"reconnectWindowSeconds":0}""", await stream.ReadEventAsync("closing", TimeSpan.FromSeconds(3)));
        await stream.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task Listener_ConnectionTerminated_ReconnectsAndNudgesAllConnections()
    {
        var reconnectWindow = TimeSpan.FromSeconds(4);
        var connectionString = fixture.CreateDatabaseConnectionString();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:Live:UnannouncedReconnectWindowSeconds"] = "4" },
            testDataTypes: true
        );
        var first = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var second = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var firstStream = await first.OpenLiveAsync();
        await using var secondStream = await second.OpenLiveAsync();
        await Task.WhenAll(firstStream.ReadEventAsync("connected"), secondStream.ReadEventAsync("connected"));

        var terminating = Stopwatch.GetTimestamp();
        Assert.Equal(1, await new DatabaseAdministration(connectionString).TerminateLiveListenerAsync());

        var reconnectTimeout = reconnectWindow + TimeSpan.FromSeconds(5);
        var arrivals = await Task.WhenAll(ReadChangedAtAsync(firstStream, reconnectTimeout), ReadChangedAtAsync(secondStream, reconnectTimeout));
        Array.Sort(arrivals);
        // Two connections are nudged at offsets 0 and half the window after the reconnect; delays only lengthen both spans
        Assert.True(Stopwatch.GetElapsedTime(terminating, arrivals[1]) >= reconnectWindow / 2 - TimeSpan.FromMilliseconds(50));
        Assert.True(Stopwatch.GetElapsedTime(arrivals[0], arrivals[1]) >= reconnectWindow / 4);
        await first.OtherDevice().SyncAsync();
        Assert.Equal("", await firstStream.ReadEventAsync("changed"));
    }

    [Fact]
    public async Task TwoInstances_ChangeThroughFirst_NudgesConnectionOnSecond()
    {
        var connectionString = fixture.CreateDatabaseConnectionString();
        // One after the other: two hosts running the test DDL at the same time fail with 23505
        await using var firstApi = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        await using var secondApi = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var writer = await SyncTestDevice.SignInAsync(firstApi);
        await using var stream = await writer.OtherDevice(secondApi).OpenLiveAsync();
        await stream.ReadEventAsync("connected");

        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), firstApi.TimeProvider.GetUtcNow(), "note"));

        Assert.Equal("", await stream.ReadEventAsync("changed"));
    }

    private static async Task<long> ReadChangedAtAsync(LiveStream stream, TimeSpan timeout)
    {
        Assert.Equal("", await stream.ReadEventAsync("changed", timeout));
        return Stopwatch.GetTimestamp();
    }
}
