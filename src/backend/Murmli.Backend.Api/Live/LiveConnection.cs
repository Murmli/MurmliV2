namespace Murmli.Backend.Api.Live;

internal sealed class LiveConnection(Guid accountId, Guid deviceId)
{
    // Asynchronous continuations keep the stream loop off the thread that ends the connection
    private readonly TaskCompletionSource<string> serverEnd = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public Guid AccountId { get; } = accountId;

    public Guid DeviceId { get; } = deviceId;

    public Task<string> ServerEnded => serverEnd.Task;

    public void End(string end) => serverEnd.TrySetResult(end);
}
