using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.ItemRefinements;
using Murmli.Backend.Api.Polling;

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

    protected override Task ExecuteAsync(CancellationToken stoppingToken) =>
        options.Value.Enabled
            ? Task.WhenAll(
                Enumerable
                    .Range(0, WorkerCount)
                    .Select(_ => PollingLoop.RunAsync(runner.RunAsync, PollInterval, LogItemRefinementInterrupted, timeProvider, stoppingToken))
            )
            : Task.CompletedTask;
}
