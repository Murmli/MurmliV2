using System.Globalization;
using System.Text;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.Live;

internal sealed class LiveStreamResult(
    LiveConnection connection,
    LiveConnectionRegistry registry,
    ApiTelemetry telemetry,
    SyncLiveOptions options,
    CancellationToken applicationStopping
) : IResult
{
    // Events without content still carry an empty data line, parsers following the specification drop events without one
    private static readonly byte[] ConnectedFrame = "event: connected\ndata:\n\n"u8.ToArray();

    private static readonly byte[] ChangedFrame = "event: changed\ndata:\n\n"u8.ToArray();

    private static readonly byte[] HeartbeatFrame = ": heartbeat\n\n"u8.ToArray();

    public async Task ExecuteAsync(HttpContext httpContext)
    {
        var response = httpContext.Response;
        response.StatusCode = StatusCodes.Status200OK;
        response.ContentType = "text/event-stream";
        response.Headers.CacheControl = "no-cache,no-store";
        response.Headers.Pragma = "no-cache";
        response.Headers.ContentEncoding = "identity";
        httpContext.Features.GetRequiredFeature<IHttpResponseBodyFeature>().DisableBuffering();
        telemetry.RecordLiveConnectionOpened();
        var end = LiveConnectionEnd.Error;
        try
        {
            end = await StreamAsync(response, httpContext.RequestAborted);
        }
        // Once the response has started, an aborted or broken write ends the stream quietly instead of as an unhandled exception
        catch (Exception exception) when (exception is IOException or OperationCanceledException)
        {
            end = httpContext.RequestAborted.IsCancellationRequested ? LiveConnectionEnd.DeviceClosed : LiveConnectionEnd.Error;
        }
        finally
        {
            registry.Unregister(connection);
            telemetry.RecordLiveConnectionEnded(end);
        }
    }

    private async Task<string> StreamAsync(HttpResponse response, CancellationToken requestAborted)
    {
        await response.StartAsync(requestAborted);
        await WriteAsync(response, ConnectedFrame, requestAborted);
        using var serverEnd = CancellationTokenSource.CreateLinkedTokenSource(requestAborted, applicationStopping);
        serverEnd.CancelAfter(options.MaxDuration + Random.Shared.NextDouble() * options.MaxDurationSpread);
        var heartbeatInterval = TimeSpan.FromSeconds(options.HeartbeatSeconds);
        var heartbeat = Task.Delay(heartbeatInterval, serverEnd.Token);
        var coalescing = Task.CompletedTask;
        while (true)
        {
            // After a written nudge the next one waits for the coalescing window; ends and heartbeats keep working meanwhile
            var nudge = coalescing.IsCompleted ? connection.NudgeRequested : coalescing;
            var completed = await Task.WhenAny(connection.ServerEnded, heartbeat, nudge);
            if (completed == heartbeat && heartbeat.IsCompletedSuccessfully)
            {
                await WriteAsync(response, HeartbeatFrame, requestAborted);
                heartbeat = Task.Delay(heartbeatInterval, serverEnd.Token);
                continue;
            }

            if (completed == nudge && nudge.IsCompletedSuccessfully)
            {
                if (nudge != coalescing)
                {
                    connection.TakeNudge();
                    await WriteAsync(response, ChangedFrame, requestAborted);
                    telemetry.RecordLiveNudgeSent();
                    coalescing = Task.Delay(options.NudgeCoalescingWindow, serverEnd.Token);
                    heartbeat = Task.Delay(heartbeatInterval, serverEnd.Token);
                }

                continue;
            }

            if (requestAborted.IsCancellationRequested)
            {
                return LiveConnectionEnd.DeviceClosed;
            }

            var (end, reconnectWindowSeconds) =
                completed == connection.ServerEnded ? (await connection.ServerEnded, 0)
                : applicationStopping.IsCancellationRequested ? (LiveConnectionEnd.Shutdown, options.ShutdownReconnectWindowSeconds)
                : (LiveConnectionEnd.MaxDuration, 0);
            registry.Unregister(connection);
            await WriteAsync(response, CreateClosingFrame(reconnectWindowSeconds), requestAborted);
            return end;
        }
    }

    private static byte[] CreateClosingFrame(int reconnectWindowSeconds) =>
        Encoding.UTF8.GetBytes(
            string.Create(CultureInfo.InvariantCulture, $"event: closing\ndata: {{\"reconnectWindowSeconds\":{reconnectWindowSeconds}}}\n\n")
        );

    private async Task WriteAsync(HttpResponse response, byte[] frame, CancellationToken cancellationToken)
    {
        connection.BeginWrite();
        try
        {
            await response.Body.WriteAsync(frame, cancellationToken);
            await response.Body.FlushAsync(cancellationToken);
        }
        finally
        {
            connection.EndWrite();
        }
    }
}
