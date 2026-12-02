using System.Diagnostics;
using System.Net;
using System.Text.Json;
using System.Threading.Channels;
using Murmli.Backend.Api.Tests.Infrastructure.SyncLoad;

namespace Murmli.Backend.Api.Tests.Infrastructure.LiveLoad;

// Behaves like the app on the live channel (docs/sync.md, Verhalten der App)
internal sealed class LiveLoadClient(SyncLoadDevice device, LiveLoadFleet fleet, Random random)
{
    // The app's own value until a sync response names the server's
    private const int BuiltInReconnectWindowSeconds = 5;

    private static readonly TimeSpan[] FailureBackoff = [.. new[] { 1, 2, 5, 10, 30, 60 }.Select(seconds => TimeSpan.FromSeconds(seconds))];

    private readonly Lock gate = new();

    private readonly List<long> syncedConnections = [];

    private readonly List<long> syncedRounds = [];

    private readonly List<long> changes = [];

    private string? token;

    private volatile int unannouncedReconnectWindowSeconds = BuiltInReconnectWindowSeconds;

    public SyncLoadDevice Device { get; } = device;

    public Task? Running { get; private set; }

    public int UnannouncedReconnectWindowSeconds => unannouncedReconnectWindowSeconds;

    public void Start(CancellationToken stopping) => Running = RunAsync(stopping);

    public long? FirstSyncedConnectionAfter(long timestamp)
    {
        lock (gate)
        {
            return First(syncedConnections, timestamp);
        }
    }

    public long? LastChange
    {
        get
        {
            lock (gate)
            {
                return changes.Count == 0 ? null : changes[^1];
            }
        }
    }

    public bool HasSyncedSince(long timestamp)
    {
        lock (gate)
        {
            return First(syncedRounds, timestamp) is not null || First(syncedConnections, timestamp) is not null;
        }
    }

    public long? FirstChangeAfter(long timestamp)
    {
        lock (gate)
        {
            return First(changes, timestamp);
        }
    }

    private static long? First(List<long> timestamps, long after)
    {
        foreach (var timestamp in timestamps)
        {
            if (timestamp >= after)
            {
                return timestamp;
            }
        }

        return null;
    }

    private static int ReadReconnectWindowSeconds(string closingData)
    {
        using var document = JsonDocument.Parse(closingData);
        return document.RootElement.GetProperty("reconnectWindowSeconds").GetInt32();
    }

    private async Task RunAsync(CancellationToken stopping)
    {
        var failedConnects = 0;
        try
        {
            while (true)
            {
                var (connected, wait) = await ConnectAsync(failedConnects, stopping);
                failedConnects = connected ? 0 : failedConnects + 1;
                await Task.Delay(wait, stopping);
            }
        }
        catch (OperationCanceledException) when (stopping.IsCancellationRequested) { }
    }

    private async Task<(bool Connected, TimeSpan Wait)> ConnectAsync(int failedConnects, CancellationToken stopping)
    {
        HttpResponseMessage response;
        try
        {
            response = await Device.OpenLiveAsync(stopping);
        }
        catch (HttpRequestException) when (!stopping.IsCancellationRequested)
        {
            fleet.CountFailure(LiveLoadFleet.ConnectOperation, status: null);
            return (false, Backoff(failedConnects));
        }

        using (response)
        {
            if (response.StatusCode == HttpStatusCode.OK)
            {
                return (true, RandomWithin(await ReadStreamAsync(response, stopping)));
            }

            return (false, Rejected(LiveLoadFleet.ConnectOperation, response.StatusCode, response.Headers.RetryAfter?.Delta, failedConnects));
        }
    }

    private async Task<int> ReadStreamAsync(HttpResponseMessage response, CancellationToken stopping)
    {
        using var connection = CancellationTokenSource.CreateLinkedTokenSource(stopping);
        var roundRequests = Channel.CreateBounded<bool>(new BoundedChannelOptions(1) { FullMode = BoundedChannelFullMode.DropWrite });
        var rounds = Task.CompletedTask;
        int? announcedWindowSeconds = null;
        try
        {
            await using var stream = await response.Content.ReadAsStreamAsync(stopping);
            using var reader = new StreamReader(stream);
            string? eventName = null;
            string? data = null;
            while (await reader.ReadLineAsync(stopping) is { } line)
            {
                if (line.Length == 0)
                {
                    if (data is not null)
                    {
                        switch (eventName)
                        {
                            case "connected":
                                rounds = RunRoundsAsync(Stopwatch.GetTimestamp(), roundRequests.Reader, connection.Token);
                                break;
                            case "changed":
                                lock (gate)
                                {
                                    changes.Add(Stopwatch.GetTimestamp());
                                }

                                roundRequests.Writer.TryWrite(true);
                                break;
                            case "closing":
                                announcedWindowSeconds = ReadReconnectWindowSeconds(data);
                                break;
                        }
                    }

                    (eventName, data) = (null, null);
                }
                else if (line.StartsWith("event:", StringComparison.Ordinal))
                {
                    eventName = line["event:".Length..].Trim();
                }
                else if (line.StartsWith("data:", StringComparison.Ordinal))
                {
                    data = line["data:".Length..].Trim();
                }
            }
        }
        catch (Exception exception) when ((exception is IOException or HttpRequestException) && !stopping.IsCancellationRequested) { }
        finally
        {
            await connection.CancelAsync();
            await rounds;
        }

        return announcedWindowSeconds ?? unannouncedReconnectWindowSeconds;
    }

    private async Task RunRoundsAsync(long connected, ChannelReader<bool> roundRequests, CancellationToken connection)
    {
        try
        {
            await SyncAsync(connection);
            lock (gate)
            {
                syncedConnections.Add(connected);
            }

            await foreach (var _ in roundRequests.ReadAllAsync(connection))
            {
                var started = Stopwatch.GetTimestamp();
                await SyncAsync(connection);
                lock (gate)
                {
                    syncedRounds.Add(started);
                }
            }
        }
        catch (OperationCanceledException) when (connection.IsCancellationRequested) { }
    }

    private async Task SyncAsync(CancellationToken connection)
    {
        var failedSyncs = 0;
        while (true)
        {
            SyncLoadExchange exchange;
            try
            {
                exchange = await Device.SyncAsync(token, []);
            }
            catch (HttpRequestException)
            {
                fleet.CountFailure(LiveLoadFleet.SyncOperation, status: null);
                await Task.Delay(Backoff(failedSyncs++), connection);
                continue;
            }

            if (exchange.Status == HttpStatusCode.OK)
            {
                var response = exchange.ReadResponse();
                token = response.Token;
                unannouncedReconnectWindowSeconds = response.Settings.LiveReconnectWindowSeconds;
                return;
            }

            await Task.Delay(Rejected(LiveLoadFleet.SyncOperation, exchange.Status, exchange.RetryAfter, failedSyncs++), connection);
        }
    }

    private TimeSpan Rejected(string operation, HttpStatusCode status, TimeSpan? retryAfter, int failures)
    {
        if (status is HttpStatusCode.TooManyRequests or HttpStatusCode.ServiceUnavailable)
        {
            fleet.CountFailure(operation, status);
            return retryAfter ?? Backoff(failures);
        }

        fleet.RecordUnexpectedStatus(operation, status);
        return Backoff(failures);
    }

    private TimeSpan Backoff(int failures) => FailureBackoff[Math.Min(failures, FailureBackoff.Length - 1)] * random.NextDouble();

    private TimeSpan RandomWithin(int windowSeconds) => TimeSpan.FromSeconds(windowSeconds) * random.NextDouble();
}
