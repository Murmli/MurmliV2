using System.Net;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Live;

[Collection<TelemetryCollection>]
public class LiveListenerTelemetryTests(PostgresFixture postgres)
{
    private static readonly TimeSpan EndTimeout = TimeSpan.FromSeconds(10);

    [Fact]
    public async Task Listener_SelfChecksDue_RecordsSucceededChecksAndConnectedListener()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Live:SelfCheckInterval"] = "00:00:00.500", ["Sync:Live:SelfCheckTimeout"] = "00:00:00.500" },
            metricSnapshots: metricSnapshots
        );

        await api.WaitForMetricsAsync(() => ReadSelfChecks(metricSnapshots).GetValueOrDefault("succeeded") >= 2);

        Assert.Equal(["succeeded"], ReadSelfChecks(metricSnapshots).Keys);
        Assert.Equal(1, TestMetrics.GetLastGaugeValue(metricSnapshots, "murmli.sync.live.listener.connected"));
        Assert.Empty(TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.restarts"));
    }

    [Fact]
    public async Task Listener_ConnectionTerminated_RecordsRestartOutageAndLogs()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        var logRecords = new List<LogRecord>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords, metricSnapshots: metricSnapshots);
        await using (api)
        {
            Assert.Equal(1, await new DatabaseAdministration(connectionString).TerminateLiveListenerAsync());

            await api.WaitForMetricsAsync(
                () => TestMetrics.CountByTags(metricSnapshots, "murmli.sync.live.listener.outage.duration").GetValueOrDefault("") >= 1
            );

            Assert.Equal(new Dictionary<string, long> { [""] = 1 }, TestMetrics.CountByTags(metricSnapshots, "murmli.sync.live.listener.outage.duration"));
            Assert.Equal(new Dictionary<string, long> { [""] = 1 }, TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.restarts"));
            Assert.Equal(1, TestMetrics.GetLastGaugeValue(metricSnapshots, "murmli.sync.live.listener.connected"));
        }

        Assert.Equal(LogLevel.Information, Assert.Single(logRecords, record => record.EventId.Name == "LiveListenerStarted").LogLevel);
        var lost = Assert.Single(logRecords, record => record.EventId.Name == "LiveListenerConnectionLost");
        Assert.Equal((2009, LogLevel.Warning), (lost.EventId.Id, lost.LogLevel));
        Assert.NotNull(lost.Exception);
        var reconnected = Assert.Single(logRecords, record => record.EventId.Name == "LiveListenerReconnected");
        Assert.Equal((2008, LogLevel.Information), (reconnected.EventId.Id, reconnected.LogLevel));
        Assert.Contains(reconnected.Attributes!, attribute => attribute.Key == "OutageDurationMilliseconds");
        Assert.DoesNotContain(logRecords, record => record.EventId.Name == "LiveListenerSelfCheckMissed");
    }

    [Fact]
    public async Task Listener_DatabaseRefusesConnections_RecordsDisconnectedAndEveryFailedAttemptUntilReconnected()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        var logRecords = new List<LogRecord>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        var administration = new DatabaseAdministration(connectionString);
        var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords, metricSnapshots: metricSnapshots);
        await using (api)
        {
            try
            {
                await administration.SetConnectionsAllowedAsync(false);
                await api.WaitForMetricsAsync(
                    () =>
                        TestMetrics.GetLastGaugeValue(metricSnapshots, "murmli.sync.live.listener.connected") == 0
                        && TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.restarts").GetValueOrDefault("") >= 2
                );
            }
            finally
            {
                await administration.SetConnectionsAllowedAsync(true);
            }

            await api.WaitForMetricsAsync(
                () => TestMetrics.CountByTags(metricSnapshots, "murmli.sync.live.listener.outage.duration").GetValueOrDefault("") >= 1
            );
            Assert.Equal(1, TestMetrics.GetLastGaugeValue(metricSnapshots, "murmli.sync.live.listener.connected"));
            Assert.Equal(new Dictionary<string, long> { [""] = 1 }, TestMetrics.CountByTags(metricSnapshots, "murmli.sync.live.listener.outage.duration"));
        }

        Assert.Equal(
            TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.restarts")[""],
            logRecords.Count(record => record.EventId.Name == "LiveListenerConnectionLost")
        );
        Assert.Single(logRecords, record => record.EventId.Name == "LiveListenerReconnected");
    }

    [Fact]
    public async Task Sync_ChangesWithinCoalescingWindow_RecordsSentAndCoalescedNudges()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Live:NudgeCoalescingWindow"] = "00:00:10" },
            testDataTypes: true,
            metricSnapshots: metricSnapshots
        );
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var writer = device.OtherDevice();
        var barrier = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var stream = await device.OpenLiveAsync();
        await using var barrierStream = await barrier.OpenLiveAsync();
        await Task.WhenAll(stream.ReadEventAsync("connected"), barrierStream.ReadEventAsync("connected"));
        // The listener handles a commit's notification asynchronously, so the account's first sync waits until the stream is registered
        await writer.SyncAsync();
        await stream.ReadEventAsync("changed");

        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "pending"));
        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "coalesced"));
        // The listener handles notifications in commit order, so the barrier's nudge proves that both notes were handled
        await barrier.OtherDevice().SyncAsync();
        await barrierStream.ReadEventAsync("changed");

        await api.WaitForMetricsAsync(() => TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.nudges.sent").GetValueOrDefault("") >= 2);
        Assert.Equal(
            (2, 1, 0),
            (
                TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.nudges.sent").GetValueOrDefault(""),
                TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.nudges.coalesced").GetValueOrDefault(""),
                TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.nudges.dropped").GetValueOrDefault("")
            )
        );
    }

    [Fact]
    public async Task DeleteMe_OpenConnection_RecordsAccountDeletedEnd()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), metricSnapshots: metricSnapshots);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(device.AuthUserId));

        await stream.ReadEventAsync("closing");
        await stream.Completion.WaitAsync(EndTimeout, TestContext.Current.CancellationToken);
        await api.WaitForMetricsAsync(
            () => TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.ended", "murmli.sync.live.end.reason").Count > 0
        );
        Assert.Equal(
            new Dictionary<string, long> { ["account_deleted"] = 1 },
            TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.ended", "murmli.sync.live.end.reason")
        );
    }

    private static Dictionary<string, long> ReadSelfChecks(List<MetricSnapshot> metricSnapshots) =>
        TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.self_checks", "murmli.sync.live.self_check.result");
}
