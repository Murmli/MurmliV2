namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class HeldAiAnswer
{
    private static readonly TimeSpan CallTimeout = TimeSpan.FromSeconds(10);

    private readonly TaskCompletionSource called = new(TaskCreationOptions.RunContinuationsAsynchronously);

    private readonly TaskCompletionSource<HttpResponseMessage> response = new(TaskCreationOptions.RunContinuationsAsynchronously);

    public Task WaitForCallAsync() => called.Task.WaitAsync(CallTimeout, TestContext.Current.CancellationToken);

    public void Release(HttpResponseMessage message) => response.SetResult(message);

    public Task<HttpResponseMessage> AnswerAsync(CancellationToken cancellationToken)
    {
        called.TrySetResult();
        return response.Task.WaitAsync(cancellationToken);
    }
}
