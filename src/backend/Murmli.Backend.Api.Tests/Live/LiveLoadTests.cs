using System.Diagnostics;
using Murmli.Backend.Api.Tests.Infrastructure.LiveLoad;
using Murmli.Backend.Api.Tests.Infrastructure.SyncLoad;

namespace Murmli.Backend.Api.Tests.Live;

[Collection<SyncLoadCollection>]
public class LiveLoadTests(SyncLoadEnvironment environment)
{
    private static readonly TimeSpan IdleStep = TimeSpan.FromSeconds(1);

    private static readonly TimeSpan DeliveryTimeout = TimeSpan.FromMinutes(2);

    private static readonly TimeSpan ReconnectStallTimeout = TimeSpan.FromMinutes(2);

    // Longer than Sync:Live:NudgeCoalescingWindow (500 ms), after which a coalesced join nudge would have been written
    private static readonly TimeSpan JoinNudgeQuiet = TimeSpan.FromSeconds(2);

    [Fact(Explicit = true)]
    public async Task Live_IdleConnections_ReportsMemoryAndCpu()
    {
        var live = await StartAsync();
        await using var fleet = await CreateFleetAsync(live);
        var failuresBeforeOpening = fleet.ReadFailures();
        var beforeOpening = await environment.ReadApiContainerAsync();
        var opening = Stopwatch.StartNew();
        await environment.AssertApiSurvivesAsync(fleet.ConnectAsync);
        var openingElapsed = opening.Elapsed;
        var afterOpening = await environment.ReadApiContainerAsync();
        var opened = Stopwatch.GetTimestamp();
        var failuresAfterOpening = fleet.ReadFailures();
        SyncLoadReport.Write(
            "idleConnections",
            "opening",
            [
                ("connections", fleet.Clients.Count),
                ("accounts", fleet.Accounts.Count),
                ("openingSeconds", openingElapsed.TotalSeconds),
                ("memoryBeforeOpeningBytes", beforeOpening.MemoryBytes),
                ("memoryAfterOpeningBytes", afterOpening.MemoryBytes),
                .. fleet.ReportFailuresSince(failuresBeforeOpening),
            ]
        );

        var window = await environment.MeasureAsync(async () =>
        {
            await Task.Delay(IdleStep, TestContext.Current.CancellationToken);
            return true;
        });

        fleet.AssertNoUnexpectedStatus();
        SyncLoadReport.Write(
            "idleConnections",
            "heartbeats",
            [
                ("connections", fleet.Clients.Count),
                ("reconnectedConnections", fleet.Clients.Count(client => client.FirstSyncedConnectionAfter(opened) is not null)),
                .. SyncLoadReport.Of(window),
                .. fleet.ReportFailuresSince(failuresAfterOpening),
            ]
        );
    }

    [Fact(Explicit = true)]
    public async Task Live_NudgeFanOut_ReportsDelay()
    {
        var live = await StartAsync();
        var settings = environment.Settings;
        var otherMembersPerScope = live.MembersPerScope - 1;
        var accounts = LiveLoadFleet.PlanDevicesPerAccount(live.Connections, settings.Seed).Count;
        Assert.True(
            live.Writers * otherMembersPerScope <= accounts,
            $"LIVE_LOAD_CONNECTIONS={live.Connections} gives {accounts} accounts, too few for LIVE_LOAD_WRITERS={live.Writers} lists with LIVE_LOAD_MEMBERS_PER_SCOPE={live.MembersPerScope}: each list needs {otherMembersPerScope} of these accounts that are members of no other list, because a changed event names no list."
        );
        await using var fleet = await CreateFleetAsync(live);
        await environment.AssertApiSurvivesAsync(fleet.ConnectAsync);
        var writers = new LiveLoadWriter[live.Writers];
        await environment.AssertApiSurvivesAsync(() =>
            Parallel.ForEachAsync(
                Enumerable.Range(0, live.Writers),
                new ParallelOptions { MaxDegreeOfParallelism = LiveLoadFleet.SetupParallelism, CancellationToken = TestContext.Current.CancellationToken },
                async (writerIndex, _) =>
                    writers[writerIndex] = await LiveLoadWriter.CreateAsync(
                        environment.HttpClient,
                        [.. Enumerable.Range(0, otherMembersPerScope).Select(memberIndex => fleet.Accounts[writerIndex * otherMembersPerScope + memberIndex])]
                    )
            )
        );
        var concerningWrite = writers.SelectMany(writer => writer.MemberConnections.Select(client => KeyValuePair.Create(client, writer))).ToDictionary();

        var joinsUnsettled = await fleet.WaitAndCountMissingAsync(concerningWrite.Keys, HasSettledAfterJoins, DeliveryTimeout);
        Assert.True(
            joinsUnsettled == 0,
            $"{joinsUnsettled} of {concerningWrite.Count} member connections got no changed event for the joins, or no {JoinNudgeQuiet.TotalSeconds} quiet seconds and round after it, within {DeliveryTimeout.TotalSeconds} seconds."
        );
        var failuresBefore = fleet.ReadFailures();
        var windowStarted = 0L;

        var window = await environment.MeasureAsync(async () =>
        {
            windowStarted = Stopwatch.GetTimestamp();
            await Task.WhenAll(writers.Select(writer => writer.ChangeAsync()));
            await fleet.WaitAndCountMissingAsync(concerningWrite.Keys, HasSyncedAfterWrite, settings.Window - Stopwatch.GetElapsedTime(windowStarted));
            return false;
        });

        var missedInWindow = concerningWrite.Keys.Count(client =>
            client.FirstChangeAfter(concerningWrite[client].Started) is not { } change || Stopwatch.GetElapsedTime(windowStarted, change) > settings.Window
        );
        var notReached = await fleet.WaitAndCountMissingAsync(concerningWrite.Keys, IsReached, DeliveryTimeout);
        List<TimeSpan> delays =
        [
            .. writers.SelectMany(writer =>
                writer
                    .MemberConnections.Select(client => client.FirstChangeAfter(writer.Started))
                    .OfType<long>()
                    .Select(change => Stopwatch.GetElapsedTime(writer.Started, change))
            ),
        ];
        IEnumerable<(string Name, double Value)> delayValues =
            delays.Count == 0
                ? []
                :
                [
                    ("medianDelayMilliseconds", SyncLoadReport.Percentile(delays, 0.5).TotalMilliseconds),
                    ("p95DelayMilliseconds", SyncLoadReport.Percentile(delays, 0.95).TotalMilliseconds),
                    ("maxDelayMilliseconds", delays.Max().TotalMilliseconds),
                ];
        fleet.AssertNoUnexpectedStatus();
        SyncLoadReport.Write(
            "nudgeFanOut",
            "changed",
            [
                ("connections", fleet.Clients.Count),
                ("writers", live.Writers),
                ("membersPerScope", live.MembersPerScope),
                ("concernedConnections", concerningWrite.Count),
                ("deliveries", delays.Count),
                ("notReached", notReached),
                ("reconnectedWithoutChanged", concerningWrite.Keys.Count(client => !IsNudged(client) && IsReached(client))),
                .. delayValues,
                ("missedInWindow", missedInWindow),
                .. SyncLoadReport.Of(window),
                .. fleet.ReportFailuresSince(failuresBefore),
            ]
        );
        Assert.True(
            notReached == 0,
            $"{notReached} of {concerningWrite.Count} connections that the changes concern got neither a changed event nor a new connection with a sync within {DeliveryTimeout.TotalSeconds} seconds after the window."
        );
        Assert.True(delays.Count > 0, "No connection that the changes concern got a changed event.");

        bool IsNudged(LiveLoadClient client) => client.FirstChangeAfter(concerningWrite[client].Started) is not null;

        bool IsReached(LiveLoadClient client) => IsReachedAfter(client, concerningWrite[client].Started);

        bool HasSyncedAfterWrite(LiveLoadClient client)
        {
            var started = concerningWrite[client].Started;
            return IsReachedAfter(client, started) && client.HasSyncedSince(client.FirstChangeAfter(started) ?? started);
        }

        bool HasSettledAfterJoins(LiveLoadClient client) =>
            IsReachedAfter(client, concerningWrite[client].LastJoinStarted)
            && (client.LastChange is not { } lastChange || (Stopwatch.GetElapsedTime(lastChange) >= JoinNudgeQuiet && client.HasSyncedSince(lastChange)));
    }

    [Fact(Explicit = true)]
    public async Task Live_ShutdownWave_ReportsReconnects()
    {
        var live = await StartAsync();
        foreach (var (phase, shutdownWindowSeconds) in new[] { ("configuredWindow", live.ShutdownWindowSeconds), ("withoutSpread", 0) })
        {
            await environment.ConfigureShutdownReconnectWindowAsync(shutdownWindowSeconds);
            await RunWaveAsync("shutdownWave", phase, live, kill: false, _ => shutdownWindowSeconds);
        }
    }

    [Fact(Explicit = true)]
    public async Task Live_KilledInstance_ReportsReconnects()
    {
        var live = await StartAsync();
        await RunWaveAsync("killedInstance", "unannounced", live, kill: true, client => client.UnannouncedReconnectWindowSeconds);
    }

    // A connection that ends at Sync:Live:MaxDuration around a change misses its nudge; the round after its next connected fetches the change
    private static bool IsReachedAfter(LiveLoadClient client, long timestamp) =>
        client.FirstChangeAfter(timestamp) is not null || client.FirstSyncedConnectionAfter(timestamp) is not null;

    private async Task<LiveLoadSettings> StartAsync()
    {
        var live = LiveLoadSettings.FromEnvironment();
        await environment.StartAsync();
        SyncLoadReport.Write(
            "live",
            "settings",
            ("connections", live.Connections),
            ("writers", live.Writers),
            ("membersPerScope", live.MembersPerScope),
            ("shutdownWindowSeconds", live.ShutdownWindowSeconds)
        );
        return live;
    }

    private Task<LiveLoadFleet> CreateFleetAsync(LiveLoadSettings live)
    {
        var seed = environment.Settings.Seed;
        return LiveLoadFleet.CreateAsync(environment.HttpClient, LiveLoadFleet.PlanDevicesPerAccount(live.Connections, seed), seed);
    }

    private async Task RunWaveAsync(string scenario, string phase, LiveLoadSettings live, bool kill, Func<LiveLoadClient, int> readReconnectWindowSeconds)
    {
        await using var fleet = await CreateFleetAsync(live);
        await environment.AssertApiSurvivesAsync(fleet.ConnectAsync);
        var failuresBefore = fleet.ReadFailures();
        var reconnectWindow = TimeSpan.FromSeconds(readReconnectWindowSeconds(fleet.Clients[0]));
        var waveStarted = Stopwatch.GetTimestamp();
        var exitCode = await environment.StopApiAsync(kill);
        var stopped = Stopwatch.GetElapsedTime(waveStarted);
        var restarted = Stopwatch.GetTimestamp();
        await environment.StartStoppedApiAsync();
        var start = await environment.ReadApiContainerAsync();

        var notReconnected = 0;
        await environment.AssertApiSurvivesAsync(async () =>
            notReconnected = await fleet.WaitAndCountMissingAsync(
                fleet.Clients,
                client => client.FirstSyncedConnectionAfter(restarted) is not null,
                reconnectWindow + ReconnectStallTimeout,
                ReconnectStallTimeout
            )
        );
        var end = await environment.ReadApiContainerAsync();

        List<TimeSpan> reconnects =
        [
            .. fleet
                .Clients.Select(client => client.FirstSyncedConnectionAfter(restarted))
                .OfType<long>()
                .Select(reconnected => Stopwatch.GetElapsedTime(restarted, reconnected)),
        ];
        var lastReconnect = reconnects.DefaultIfEmpty().Max();
        fleet.AssertNoUnexpectedStatus();
        SyncLoadReport.Write(
            scenario,
            phase,
            [
                ("connections", fleet.Clients.Count),
                ("notReconnected", notReconnected),
                ("reconnectWindowSeconds", reconnectWindow.TotalSeconds),
                ("stopSeconds", stopped.TotalSeconds),
                ("exitCode", exitCode),
                ("allReconnectedSeconds", Stopwatch.GetElapsedTime(waveStarted, restarted).TotalSeconds + lastReconnect.TotalSeconds),
                ("allReconnectedAfterStartSeconds", lastReconnect.TotalSeconds),
                ("peakReconnectsPerSecond", reconnects.CountBy(reconnect => (int)reconnect.TotalSeconds).Select(second => second.Value).DefaultIfEmpty().Max()),
                ("meanReconnectsPerSecond", reconnects.Count == 0 ? 0 : reconnects.Count / lastReconnect.TotalSeconds),
                .. SyncLoadReport.Of(environment.CreateWindow(reconnects.Count, start, end)),
                .. fleet.ReportFailuresSince(failuresBefore),
            ]
        );
        Assert.True(
            notReconnected == 0,
            $"{notReconnected} of {fleet.Clients.Count} live connections did not reconnect and sync; no further one reconnected for {ReconnectStallTimeout.TotalSeconds} seconds after the reconnect window of {reconnectWindow.TotalSeconds} seconds."
        );
    }
}
