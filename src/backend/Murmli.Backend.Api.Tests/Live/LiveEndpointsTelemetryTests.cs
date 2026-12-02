using System.Diagnostics;
using System.Net;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Live;

[Collection<TelemetryCollection>]
public class LiveEndpointsTelemetryTests(PostgresFixture postgres)
{
    private const string ZeroWindowClosing = """{"reconnectWindowSeconds":0}""";

    private static readonly TimeSpan EndTimeout = TimeSpan.FromSeconds(10);

    [Fact]
    public async Task Connect_ConnectionsOpenedRejectedAndEnded_EmitDocumentedTelemetryWithoutHttpMetricsOrErrorLogs()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var metricSnapshots = new List<MetricSnapshot>();
        var logRecords = new List<LogRecord>();
        var activities = new List<Activity>();
        long? activeConnections;
        var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?>
            {
                ["Sync:Live:MaxDuration"] = "00:00:03",
                ["Sync:Live:MaxDurationSpread"] = "00:00:00",
                ["Sync:Live:MaxConnectionsPerAccount"] = "2",
                ["Sync:RateLimits:LiveConnectsPerDevicePerMinute"] = "2",
            },
            activities: activities,
            logRecords: logRecords,
            metricSnapshots: metricSnapshots
        );
        SyncTestDevice third;
        LiveStream shutdownStream;
        try
        {
            var first = await SyncTestDevice.SignInAsync(api, firstSync: false);
            var second = first.OtherDevice();
            await using var replaced = await first.OpenLiveAsync();
            await replaced.ReadEventAsync("connected");
            await using var replacement = await first.OpenLiveAsync();
            await using var secondStream = await second.OpenLiveAsync();
            await replacement.ReadEventAsync("connected");
            await secondStream.ReadEventAsync("connected");
            third = first.OtherDevice();
            using var connectionLimited = await third.SendLiveAsync(third.DeviceId.ToString());
            using var rateLimited = await first.SendLiveAsync(first.DeviceId.ToString());
            using var invalid = await first.SendLiveAsync("not-a-guid");
            using var accountGone = await SyncTestDevice.WithoutAccount(api).SendLiveAsync(Guid.NewGuid().ToString());
            Assert.Equal(
                (HttpStatusCode.TooManyRequests, HttpStatusCode.TooManyRequests, HttpStatusCode.BadRequest, HttpStatusCode.Gone),
                (connectionLimited.StatusCode, rateLimited.StatusCode, invalid.StatusCode, accountGone.StatusCode)
            );
            Assert.Equal(ZeroWindowClosing, await replaced.ReadEventAsync("closing"));
            await replaced.Completion.WaitAsync(EndTimeout, cancellationToken);
            api.FlushMetrics();
            activeConnections = TestMetrics.GetLastGaugeValue(metricSnapshots, "murmli.sync.live.connections.active");
            Assert.Equal(ZeroWindowClosing, await replacement.ReadEventAsync("closing"));
            Assert.Equal(ZeroWindowClosing, await secondStream.ReadEventAsync("closing"));
            await Task.WhenAll(replacement.Completion, secondStream.Completion).WaitAsync(EndTimeout, cancellationToken);
            await using (var closedByDevice = await third.OpenLiveAsync())
            {
                await closedByDevice.ReadEventAsync("connected");
            }

            // The server sees the closed device only once Kestrel cancels RequestAborted; stopping the host earlier ends the stream as shutdown
            await api.WaitForMetricsAsync(() =>
                TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.ended", "murmli.sync.live.end.reason").Values.Sum() == 4
            );

            shutdownStream = await second.OpenLiveAsync(ownHttpClient: true);
            await shutdownStream.ReadEventAsync("connected");
        }
        catch
        {
            await api.DisposeAsync();
            throw;
        }

        await using (shutdownStream)
        {
            await api.DisposeAsync();
            Assert.Equal("""{"reconnectWindowSeconds":60}""", await shutdownStream.ReadEventAsync("closing"));
        }

        Assert.Contains(
            activities,
            activity => activity.Kind == ActivityKind.Server && Equals(activity.GetTagItem("DeviceId"), third.DeviceId.ToString())
        );
        var routes = TestMetrics.GetTagValues(metricSnapshots, "http.server.request.duration", "http.route");
        Assert.Contains("/v1/users/me", routes);
        Assert.DoesNotContain(LiveStream.Path, routes);

        Assert.Equal(2, activeConnections);
        Assert.Equal(new Dictionary<string, long> { [""] = 5 }, TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.opened"));
        Assert.Equal(
            new Dictionary<string, long>
            {
                ["replaced"] = 1,
                ["max_duration"] = 2,
                ["shutdown"] = 1,
                ["device_closed"] = 1,
            },
            TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.ended", "murmli.sync.live.end.reason")
        );
        Assert.Equal(
            new Dictionary<string, long>
            {
                ["connection_limit"] = 1,
                ["rate_limited"] = 1,
                ["invalid_request"] = 1,
                ["account_gone"] = 1,
            },
            TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.rejected", "murmli.sync.live.rejection.reason")
        );
        Assert.DoesNotContain(
            logRecords,
            record => record.LogLevel >= LogLevel.Error && record.CategoryName?.StartsWith("Microsoft.AspNetCore", StringComparison.Ordinal) == true
        );
    }
}
