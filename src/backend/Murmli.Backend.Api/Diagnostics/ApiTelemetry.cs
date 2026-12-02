using System.Diagnostics.Metrics;

namespace Murmli.Backend.Api.Diagnostics;

internal sealed class ApiTelemetry
{
    private const string MeterName = "Murmli.Backend.Api";

    private readonly Counter<long> rejectedSyncRequests;

    private readonly Counter<long> openedLiveConnections;

    private readonly Counter<long> endedLiveConnections;

    private readonly Counter<long> rejectedLiveConnections;

    private readonly Counter<long> sentLiveNudges;

    private readonly Counter<long> coalescedLiveNudges;

    private readonly Counter<long> droppedLiveNudges;

    private readonly Counter<long> liveListenerRestarts;

    private readonly Histogram<double> liveListenerOutageDuration;

    private readonly Counter<long> liveListenerSelfChecks;

    private long activeLiveConnections;

    private long liveListenerConnected;

    public ApiTelemetry(IMeterFactory meterFactory)
    {
        var meter = meterFactory.Create(MeterName);
        rejectedSyncRequests = meter.CreateCounter<long>("murmli.sync.requests.rejected", "{request}");
        openedLiveConnections = meter.CreateCounter<long>("murmli.sync.live.connections.opened", "{connection}");
        endedLiveConnections = meter.CreateCounter<long>("murmli.sync.live.connections.ended", "{connection}");
        rejectedLiveConnections = meter.CreateCounter<long>("murmli.sync.live.connections.rejected", "{connection}");
        meter.CreateObservableGauge("murmli.sync.live.connections.active", () => Interlocked.Read(ref activeLiveConnections), "{connection}");
        sentLiveNudges = meter.CreateCounter<long>("murmli.sync.live.nudges.sent", "{nudge}");
        coalescedLiveNudges = meter.CreateCounter<long>("murmli.sync.live.nudges.coalesced", "{nudge}");
        droppedLiveNudges = meter.CreateCounter<long>("murmli.sync.live.nudges.dropped", "{nudge}");
        meter.CreateObservableGauge("murmli.sync.live.listener.connected", () => Interlocked.Read(ref liveListenerConnected), "{connection}");
        liveListenerRestarts = meter.CreateCounter<long>("murmli.sync.live.listener.restarts", "{restart}");
        liveListenerOutageDuration = meter.CreateHistogram<double>("murmli.sync.live.listener.outage.duration", "s");
        liveListenerSelfChecks = meter.CreateCounter<long>("murmli.sync.live.listener.self_checks", "{check}");
    }

    public void RecordSyncRequestRejected(string rejection) =>
        rejectedSyncRequests.Add(1, new KeyValuePair<string, object?>("murmli.sync.rejection.reason", rejection));

    public void RecordLiveConnectionOpened()
    {
        Interlocked.Increment(ref activeLiveConnections);
        openedLiveConnections.Add(1);
    }

    public void RecordLiveConnectionEnded(string end)
    {
        Interlocked.Decrement(ref activeLiveConnections);
        endedLiveConnections.Add(1, new KeyValuePair<string, object?>("murmli.sync.live.end.reason", end));
    }

    public void RecordLiveConnectionRejected(string rejection) =>
        rejectedLiveConnections.Add(1, new KeyValuePair<string, object?>("murmli.sync.live.rejection.reason", rejection));

    public void RecordLiveNudgeSent() => sentLiveNudges.Add(1);

    public void RecordLiveNudgeCoalesced() => coalescedLiveNudges.Add(1);

    public void RecordLiveNudgeDropped() => droppedLiveNudges.Add(1);

    public void RecordLiveListenerConnected(TimeSpan? outageDuration)
    {
        Interlocked.Exchange(ref liveListenerConnected, 1);
        if (outageDuration is { } duration)
        {
            liveListenerOutageDuration.Record(duration.TotalSeconds);
        }
    }

    public void RecordLiveListenerLost()
    {
        Interlocked.Exchange(ref liveListenerConnected, 0);
        liveListenerRestarts.Add(1);
    }

    public void RecordLiveListenerSelfCheck(string result) =>
        liveListenerSelfChecks.Add(1, new KeyValuePair<string, object?>("murmli.sync.live.self_check.result", result));
}
