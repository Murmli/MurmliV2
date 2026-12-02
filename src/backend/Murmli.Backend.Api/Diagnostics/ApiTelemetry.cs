using System.Diagnostics.Metrics;

namespace Murmli.Backend.Api.Diagnostics;

internal sealed class ApiTelemetry
{
    private const string MeterName = "Murmli.Backend.Api";

    private readonly Counter<long> rejectedSyncRequests;

    private readonly Counter<long> openedLiveConnections;

    private readonly Counter<long> endedLiveConnections;

    private readonly Counter<long> rejectedLiveConnections;

    private long activeLiveConnections;

    public ApiTelemetry(IMeterFactory meterFactory)
    {
        var meter = meterFactory.Create(MeterName);
        rejectedSyncRequests = meter.CreateCounter<long>("murmli.sync.requests.rejected", "{request}");
        openedLiveConnections = meter.CreateCounter<long>("murmli.sync.live.connections.opened", "{connection}");
        endedLiveConnections = meter.CreateCounter<long>("murmli.sync.live.connections.ended", "{connection}");
        rejectedLiveConnections = meter.CreateCounter<long>("murmli.sync.live.connections.rejected", "{connection}");
        meter.CreateObservableGauge("murmli.sync.live.connections.active", () => Interlocked.Read(ref activeLiveConnections), "{connection}");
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
}
