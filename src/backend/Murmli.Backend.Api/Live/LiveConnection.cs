using Murmli.Backend.Api.Diagnostics;

namespace Murmli.Backend.Api.Live;

internal sealed class LiveConnection(Guid accountId, Guid deviceId, ApiTelemetry telemetry)
{
    // Asynchronous continuations keep the stream loop off the thread that ends or nudges the connection
    private readonly TaskCompletionSource<string> serverEnd = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private readonly Lock gate = new();

    private TaskCompletionSource nudgeRequest = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private bool nudgePending;

    private volatile bool writing;

    public Guid AccountId { get; } = accountId;

    public Guid DeviceId { get; } = deviceId;

    public Task<string> ServerEnded => serverEnd.Task;

    public Task NudgeRequested
    {
        get
        {
            lock (gate)
            {
                return nudgeRequest.Task;
            }
        }
    }

    public void End(string end) => serverEnd.TrySetResult(end);

    public void Nudge()
    {
        TaskCompletionSource? request = null;
        lock (gate)
        {
            if (!nudgePending)
            {
                nudgePending = true;
                request = nudgeRequest;
            }
        }

        if (request is not null)
        {
            request.TrySetResult();
        }
        else if (writing)
        {
            telemetry.RecordLiveNudgeDropped();
        }
        else
        {
            telemetry.RecordLiveNudgeCoalesced();
        }
    }

    // Called before the nudge is written, so a nudge arriving during the write is written afterwards
    public void TakeNudge()
    {
        lock (gate)
        {
            nudgePending = false;
            nudgeRequest = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        }
    }

    public void BeginWrite() => writing = true;

    public void EndWrite() => writing = false;
}
