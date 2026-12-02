using System.Diagnostics;
using System.Net;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Live;

[Collection<TelemetryCollection>]
public class LiveListenerTelemetryTests(PostgresFixture postgres)
{
    private static readonly TimeSpan MetricTimeout = TimeSpan.FromSeconds(10);

    private static readonly TimeSpan MetricPollInterval = TimeSpan.FromMilliseconds(50);

    [Fact]
    public async Task Listener_SelfChecksDue_RecordsSucceededChecksAndConnectedListener()
    {
        var metricSnapshots = new List<MetricSnapshot>();
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Live:SelfCheckInterval"] = "00:00:00.500", ["Sync:Live:SelfCheckTimeout"] = "00:00:00.500" },
            metricSnapshots: metricSnapshots
        );

        await WaitForMetricsAsync(api, () => ReadSelfChecks(metricSnapshots).GetValueOrDefault("succeeded") >= 2);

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

            await WaitForMetricsAsync(
                api,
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
                await WaitForMetricsAsync(
                    api,
                    () =>
                        TestMetrics.GetLastGaugeValue(metricSnapshots, "murmli.sync.live.listener.connected") == 0
                        && TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.restarts").GetValueOrDefault("") >= 2
                );
            }
            finally
            {
                await administration.SetConnectionsAllowedAsync(true);
            }

            await WaitForMetricsAsync(
                api,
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
        var device = await SyncTestDevice.SignInAsync(api);
        var writer = device.OtherDevice();
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");
        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "first"));
        await stream.ReadEventAsync("changed");

        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "pending"));
        await writer.ApplyAllAsync(writer.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "coalesced"));

        await WaitForMetricsAsync(
            api,
            () => TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.nudges.coalesced").GetValueOrDefault("") >= 1
        );
        Assert.Equal(
            (1, 1, 0),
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
        var device = await SyncTestDevice.SignInAsync(api);
        await using var stream = await device.OpenLiveAsync();
        await stream.ReadEventAsync("connected");

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(device.AuthUserId));

        await stream.ReadEventAsync("closing");
        await stream.Completion.WaitAsync(MetricTimeout, TestContext.Current.CancellationToken);
        await WaitForMetricsAsync(
            api,
            () => TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.ended", "murmli.sync.live.end.reason").Count > 0
        );
        Assert.Equal(
            new Dictionary<string, long> { ["account_deleted"] = 1 },
            TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.connections.ended", "murmli.sync.live.end.reason")
        );
    }

    private static Dictionary<string, long> ReadSelfChecks(List<MetricSnapshot> metricSnapshots) =>
        TestMetrics.SumByTags(metricSnapshots, "murmli.sync.live.listener.self_checks", "murmli.sync.live.self_check.result");

    private static async Task WaitForMetricsAsync(ApiHost api, Func<bool> condition)
    {
        var start = Stopwatch.GetTimestamp();
        while (true)
        {
            api.FlushMetrics();
            if (condition())
            {
                return;
            }

            Assert.True(Stopwatch.GetElapsedTime(start) < MetricTimeout, $"The expected metrics did not arrive within {MetricTimeout.TotalSeconds} seconds.");
            await Task.Delay(MetricPollInterval, TestContext.Current.CancellationToken);
        }
    }
}
