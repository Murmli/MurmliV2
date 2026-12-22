using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Murmli.Backend.Billing.Configuration;
using Murmli.Backend.Data;

namespace Murmli.Backend.Billing.Settings;

// The host calls StartingAsync after ValidateOnStart and before the web server listens
internal sealed class BillingSettingsSeeder(IServiceScopeFactory scopeFactory) : IHostedLifecycleService
{
    public async Task StartingAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var defaults = scope.ServiceProvider.GetRequiredService<BillingDefaults>();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        string[] names = [.. BillingSettings.All.Select(setting => setting.Name)];
        string[] values = [.. BillingSettings.All.Select(defaults.Get)];
        // ExecuteSqlAsync does not retry by itself; a replay finds the entries and changes nothing.
        // NOT EXISTS never waits for an open manual change of an entry; ON CONFLICT covers instances starting at the same time
        await context
            .Database.CreateExecutionStrategy()
            .ExecuteAsync(
                attemptCancellationToken =>
                    context.Database.ExecuteSqlAsync(
                        $"""
                        INSERT INTO billing.settings (name, value)
                        SELECT name, value FROM unnest({names}, {values}) AS defaults (name, value)
                        WHERE NOT EXISTS (SELECT 1 FROM billing.settings AS existing WHERE existing.name = defaults.name)
                        ON CONFLICT (name) DO NOTHING
                        """,
                        attemptCancellationToken
                    ),
                cancellationToken
            );
    }

    public Task StartAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StartedAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StoppingAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StoppedAsync(CancellationToken cancellationToken) => Task.CompletedTask;
}
