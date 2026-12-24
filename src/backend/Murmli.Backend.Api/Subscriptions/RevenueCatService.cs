using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.RevenueCat;

namespace Murmli.Backend.Api.Subscriptions;

internal sealed partial class RevenueCatService(
    RevenueCatRunner runner,
    TimeProvider timeProvider,
    IOptions<RevenueCatOptions> options,
    ILogger<RevenueCatService> logger
) : BackgroundService
{
    private static readonly TimeSpan PollInterval = TimeSpan.FromSeconds(5);

    private static readonly TimeSpan PauseAfterInterruption = TimeSpan.FromMinutes(1);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (options.Value.BackgroundEnabled)
        {
            var pause = PollInterval;
            try
            {
                await runner.RunAsync(stoppingToken);
            }
            catch (Exception exception) when (!stoppingToken.IsCancellationRequested)
            {
                // Not rethrown: an exception leaving the service would stop the API host
                LogRevenueCatRunInterrupted(exception);
                pause = PauseAfterInterruption;
            }

            await Task.Delay(pause, timeProvider, stoppingToken);
        }
    }
}
