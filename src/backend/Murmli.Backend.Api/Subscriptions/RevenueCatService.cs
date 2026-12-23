using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Polling;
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

    protected override Task ExecuteAsync(CancellationToken stoppingToken) =>
        options.Value.BackgroundEnabled
            ? PollingLoop.RunAsync(runner.RunAsync, PollInterval, LogRevenueCatRunInterrupted, timeProvider, stoppingToken)
            : Task.CompletedTask;
}
