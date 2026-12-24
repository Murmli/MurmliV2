namespace Murmli.Backend.Api.Polling;

internal static class PollingLoop
{
    private static readonly TimeSpan PauseAfterInterruption = TimeSpan.FromMinutes(1);

    public static async Task RunAsync(
        Func<CancellationToken, Task> runAsync,
        TimeSpan interval,
        Action<Exception> logInterruption,
        TimeProvider timeProvider,
        CancellationToken stoppingToken
    )
    {
        while (true)
        {
            var pause = interval;
            try
            {
                await runAsync(stoppingToken);
            }
            catch (Exception exception) when (!stoppingToken.IsCancellationRequested)
            {
                // Not rethrown: an exception leaving the service would stop the API host
                logInterruption(exception);
                pause = PauseAfterInterruption;
            }

            await Task.Delay(pause, timeProvider, stoppingToken);
        }
    }
}
