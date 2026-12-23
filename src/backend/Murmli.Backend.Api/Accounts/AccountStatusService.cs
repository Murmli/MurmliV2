using System.Runtime.ExceptionServices;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Sync.Accounts;
using OpenTelemetry;

namespace Murmli.Backend.Api.Accounts;

internal sealed partial class AccountStatusService(
    IServiceScopeFactory scopeFactory,
    TimeProvider timeProvider,
    IOptions<AccountStatusOptions> options,
    ILogger<AccountStatusService> logger
) : BackgroundService
{
    private static readonly TimeSpan PollInterval = TimeSpan.FromSeconds(2);

    private static readonly TimeSpan PauseAfterInterruption = TimeSpan.FromMinutes(1);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (options.Value.BackgroundEnabled)
        {
            var pause = PollInterval;
            try
            {
                await RefreshChangedAsync(stoppingToken);
            }
            catch (Exception exception) when (!stoppingToken.IsCancellationRequested)
            {
                // Not rethrown: an exception leaving the service would stop the API host
                LogAccountStatusInterrupted(exception);
                pause = PauseAfterInterruption;
            }

            await Task.Delay(pause, timeProvider, stoppingToken);
        }
    }

    private async Task RefreshChangedAsync(CancellationToken cancellationToken)
    {
        Exception? failure = null;
        foreach (var change in await GetChangesAsync(cancellationToken))
        {
            await using var scope = scopeFactory.CreateAsyncScope();
            try
            {
                await scope.ServiceProvider.GetRequiredService<SharedSubscriptionMembership>().FollowPayerAsync(change.AccountId, cancellationToken);
                await scope.ServiceProvider.GetRequiredService<SyncAccountLifecycle>().RefreshAccountStatusAsync(change.AccountId, cancellationToken);
                // A crash before this only repeats the refresh, which then finds nothing to write
                await scope.ServiceProvider.GetRequiredService<CreditLedger>().CompleteAccessChangeAsync(change, cancellationToken);
            }
            // The other accounts must not wait for the one that fails
            catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
            {
                failure ??= exception;
            }
        }

        if (failure is not null)
        {
            ExceptionDispatchInfo.Throw(failure);
        }
    }

    private async Task<List<AccountAccessChange>> GetChangesAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        // An idle instance polls every few seconds, without this every poll would leave traces and command logs
        using var suppression = SuppressInstrumentationScope.Begin();
        return await scope.ServiceProvider.GetRequiredService<CreditLedger>().GetAccessChangesAsync(cancellationToken);
    }
}
