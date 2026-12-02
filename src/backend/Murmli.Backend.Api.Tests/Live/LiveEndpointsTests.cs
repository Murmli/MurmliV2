using System.Diagnostics;
using System.Net;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Live;

public class LiveEndpointsTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private const string ZeroWindowClosing = """{"reconnectWindowSeconds":0}""";

    private static readonly TimeSpan EndTimeout = TimeSpan.FromSeconds(10);

    [Fact]
    public async Task Connect_SignedIn_SendsConnectedWithoutCachingOrCompression()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);

        await using var stream = await device.OpenLiveAsync(acceptEncoding: "gzip");

        Assert.Equal("", await stream.ReadEventAsync("connected"));
        Assert.Equal("text/event-stream", stream.Response.Content.Headers.ContentType?.MediaType);
        Assert.Equal(new[] { "identity" }, stream.Response.Content.Headers.ContentEncoding);
        Assert.Equal((true, true), (stream.Response.Headers.CacheControl?.NoCache, stream.Response.Headers.CacheControl?.NoStore));
        Assert.Equal("no-cache", Assert.Single(stream.Response.Headers.Pragma).Name);
    }

    [Fact]
    public async Task Connect_WithoutToken_ReturnsUnauthorized()
    {
        using var response = await LiveStream.SendAsync(fixture.Api.HttpClient, token: null, Guid.NewGuid().ToString());

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Connect_TokenWithoutSubject_ReturnsForbidden()
    {
        using var response = await LiveStream.SendAsync(fixture.Api.HttpClient, TestTokens.CreateWithoutSubject(), Guid.NewGuid().ToString());

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
    }

    [Fact]
    public async Task Connect_AccountBeingDeleted_ReturnsAccountGone()
    {
        await using var api = await ApiHost.StartAsync(fixture.CreateDatabaseConnectionString(), testDataTypes: true);
        var device = await SyncTestDevice.SignInAsync(api);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));

        using var response = await device.SendLiveAsync("not-a-guid");

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("not-a-guid")]
    [InlineData("00000000-0000-1000-8000-000000000000")]
    [InlineData("{6f9619ff-8b86-4011-b42d-00c04fc964ff}")]
    public async Task Connect_InvalidDeviceId_ReturnsInvalidRequest(string? deviceId)
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);

        using var response = await device.SendLiveAsync(deviceId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task Connect_Idle_SendsHeartbeatComments()
    {
        await using var api = await StartApiAsync(("Sync:Live:HeartbeatSeconds", "1"));
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await using var stream = await device.OpenLiveAsync();

        await stream.ReadEventAsync("connected");
        Assert.Equal(("heartbeat", "heartbeat"), (await stream.ReadCommentAsync(), await stream.ReadCommentAsync()));
    }

    [Fact]
    public async Task Connect_MaxDurationReached_AnnouncesZeroWindowAndEnds()
    {
        await using var api = await StartApiAsync(("Sync:Live:MaxDuration", "00:00:00.300"), ("Sync:Live:MaxDurationSpread", "00:00:00"));
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        await using var stream = await device.OpenLiveAsync();

        await stream.ReadEventAsync("connected");
        Assert.Equal(ZeroWindowClosing, await stream.ReadEventAsync("closing"));
        await stream.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task Connect_SameDeviceAgain_ReplacesFirstWithZeroWindowAnnouncement()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api, firstSync: false);
        await using var first = await device.OpenLiveAsync();
        await first.ReadEventAsync("connected");

        await using var second = await device.OpenLiveAsync();

        await second.ReadEventAsync("connected");
        Assert.Equal(ZeroWindowClosing, await first.ReadEventAsync("closing"));
        await first.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task Connect_AccountMaximumReached_RejectsWithRetryAfterAndKeepsExistingConnections()
    {
        await using var api = await StartApiAsync(("Sync:Live:MaxConnectionsPerAccount", "2"), ("Sync:Live:HeartbeatSeconds", "1"));
        var first = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var second = first.OtherDevice();
        var third = first.OtherDevice();
        await using var firstStream = await first.OpenLiveAsync();
        await using var secondStream = await second.OpenLiveAsync();
        await firstStream.ReadEventAsync("connected");
        await secondStream.ReadEventAsync("connected");

        using (var rejected = await third.SendLiveAsync(third.DeviceId.ToString()))
        {
            await SyncTestDevice.AssertProblemAsync(rejected, HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
            Assert.Equal(TimeSpan.FromSeconds(300), rejected.Headers.RetryAfter?.Delta);
        }

        await Task.WhenAll(firstStream.AssertNoEventAsync(TimeSpan.FromSeconds(2)), secondStream.AssertNoEventAsync(TimeSpan.FromSeconds(2)));
        Assert.Equal(("heartbeat", "heartbeat"), (await firstStream.ReadCommentAsync(), await secondStream.ReadCommentAsync()));
        await using var replacement = await first.OpenLiveAsync();
        await replacement.ReadEventAsync("connected");
        Assert.Equal(ZeroWindowClosing, await firstStream.ReadEventAsync("closing"));
    }

    [Fact]
    public async Task Connect_DeviceConnectLimitReached_ReturnsRateLimited()
    {
        await using var api = await StartApiAsync(("Sync:RateLimits:LiveConnectsPerDevicePerMinute", "2"));
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using (var first = await device.OpenLiveAsync())
        {
            await first.ReadEventAsync("connected");
        }

        await using (var second = await device.OpenLiveAsync())
        {
            await second.ReadEventAsync("connected");
        }

        using var response = await device.SendLiveAsync(device.DeviceId.ToString());
        await using var otherDevice = await device.OtherDevice().OpenLiveAsync();
        var otherAccount = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var sameDeviceIdOfOtherAccount = await LiveStream.OpenAsync(api.HttpClient, otherAccount.AuthUserId, device.DeviceId);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        Assert.InRange(Assert.NotNull(response.Headers.RetryAfter?.Delta), TimeSpan.FromSeconds(1), TimeSpan.FromSeconds(60));
        await otherDevice.ReadEventAsync("connected");
        await sameDeviceIdOfOtherAccount.ReadEventAsync("connected");
    }

    [Fact]
    public async Task Connect_HostAlreadyStopping_SendsConnectedAndAnnouncesShutdownWindow()
    {
        await using var api = await StartApiAsync(("Sync:Live:ShutdownReconnectWindowSeconds", "42"));
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        api.Services.GetRequiredService<IHostApplicationLifetime>().StopApplication();

        await using var stream = await device.OpenLiveAsync();

        await stream.ReadEventAsync("connected");
        Assert.Equal("""{"reconnectWindowSeconds":42}""", await stream.ReadEventAsync("closing"));
        await stream.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task HostStops_OpenConnection_AnnouncesShutdownWindowAndEnds()
    {
        var api = await StartApiAsync(("Sync:Live:ShutdownReconnectWindowSeconds", "42"));
        LiveStream stream;
        try
        {
            var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
            // The stream has its own client, ApiHost disposes its client before it stops the host
            stream = await device.OpenLiveAsync(ownHttpClient: true);
            await stream.ReadEventAsync("connected");
        }
        catch
        {
            await api.DisposeAsync();
            throw;
        }

        await using (stream)
        {
            var start = Stopwatch.GetTimestamp();
            var stopping = api.DisposeAsync().AsTask();

            Assert.Equal("""{"reconnectWindowSeconds":42}""", await stream.ReadEventAsync("closing"));
            await stream.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
            await stopping.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
            Assert.True(Stopwatch.GetElapsedTime(start) < EndTimeout, "The host waited for the live connection instead of ending it.");
        }
    }

    private Task<ApiHost> StartApiAsync(params (string Key, string Value)[] configuration) =>
        ApiHost.StartAsync(
            fixture.CreateDatabaseConnectionString(),
            configuration.ToDictionary(setting => setting.Key, string? (setting) => setting.Value)
        );
}
