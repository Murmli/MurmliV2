namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class HeldAiAnswer
{
    private static readonly TimeSpan CallTimeout = TimeSpan.FromSeconds(10);

    private readonly TaskCompletionSource called = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private readonly TaskCompletionSource cancelled = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private readonly TaskCompletionSource<HttpResponseMessage> response = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public Task WaitForCallAsync() => called.Task.WaitAsync(CallTimeout, TestContext.Current.CancellationToken);

    public Task WaitForCancellationAsync() => cancelled.Task.WaitAsync(CallTimeout, TestContext.Current.CancellationToken);

    public void Release(HttpResponseMessage message) => response.SetResult(message);

    public async Task<HttpResponseMessage> AnswerAsync(CancellationToken cancellationToken)
    {
        called.TrySetResult();
        try
        {
            return await response.Task.WaitAsync(cancellationToken);
        }
        catch (OperationCanceledException)
        {
            cancelled.TrySetResult();
            throw;
        }
    }
}
