using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.ItemRefinements;

namespace Murmli.Backend.Api.ShoppingLists;

internal sealed partial class ItemRefinementService(
    ItemRefinementRunner runner,
    TimeProvider timeProvider,
    IOptions<ItemRefinementOptions> options,
    ILogger<ItemRefinementService> logger
) : BackgroundService
{
    private const int WorkerCount = 4;

    private static readonly TimeSpan PollInterval = TimeSpan.FromSeconds(5);

    private static readonly TimeSpan PauseAfterInterruption = TimeSpan.FromMinutes(1);

    protected override Task ExecuteAsync(CancellationToken stoppingToken) =>
        options.Value.Enabled ? Task.WhenAll(Enumerable.Range(0, WorkerCount).Select(_ => WorkAsync(stoppingToken))) : Task.CompletedTask;

    private async Task WorkAsync(CancellationToken stoppingToken)
    {
        while (true)
        {
            var pause = PollInterval;
            try
            {
                await runner.RunAsync(stoppingToken);
            }
            catch (Exception exception) when (!stoppingToken.IsCancellationRequested)
            {
                // Not rethrown: an exception leaving the service would stop the API host
                LogItemRefinementInterrupted(exception);
                pause = PauseAfterInterruption;
            }

            await Task.Delay(pause, timeProvider, stoppingToken);
        }
    }
}
