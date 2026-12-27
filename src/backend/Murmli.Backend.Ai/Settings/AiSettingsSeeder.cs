using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.Providers;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Billing;
using Npgsql;

namespace Murmli.Backend.Ai.Settings;

// The host calls StartingAsync after ValidateOnStart and before the web server listens
internal sealed class AiSettingsSeeder(
    IServiceScopeFactory scopeFactory,
    IOptions<AnthropicOptions> options,
    AiKeyProtector keyProtector,
    AiSettingsReader settingsReader
) : IHostedLifecycleService
{
    private const string NoStartValue = "none";

    public async Task StartingAsync(CancellationToken cancellationToken)
    {
        await StoreStartKeysAsync(cancellationToken);
        await StoreStartModelsAsync(cancellationToken);
        // An instance starting at the same time can have encrypted the keys with a key ring entry this one does not know yet.
        // Data Protection only looks for it again during the first minutes, so the keys are read now
        await settingsReader.GetAsync(cancellationToken);
    }

    public Task StartAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StartedAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StoppingAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    public Task StoppedAsync(CancellationToken cancellationToken) => Task.CompletedTask;

    private async Task StoreStartKeysAsync(CancellationToken cancellationToken)
    {
        if (options.Value.ApiKeys?.Trim() is null or "" or NoStartValue)
        {
            return;
        }

        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        if (await context.Set<AiProviderKeyList>().AnyAsync(list => list.Provider == AiProviders.Anthropic, cancellationToken))
        {
            return;
        }

        context.Add(new AiProviderKeyList { Provider = AiProviders.Anthropic, Version = 1 });
        context.AddRange(
            options
                .Value.ApiKeys.Split(',', StringSplitOptions.TrimEntries)
                .Select(
                    (apiKey, index) =>
                        new AiProviderKey
                        {
                            Id = Guid.NewGuid(),
                            Provider = AiProviders.Anthropic,
                            Name = $"Startwert {index + 1}",
                            ProtectedKey = keyProtector.Protect(apiKey),
                            LastCharacters = AiKeyFormat.GetLastCharacters(apiKey),
                            Position = index + 1,
                        }
                )
        );
        try
        {
            await context.SaveChangesAsync(cancellationToken);
        }
        // Another instance was faster, or this is the replay of a commit whose answer was lost: either way the keys are stored
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        { }
    }

    private async Task StoreStartModelsAsync(CancellationToken cancellationToken)
    {
        if (options.Value.Model?.Trim() is null or "" or NoStartValue)
        {
            return;
        }

        foreach (var actionKind in CreditActionKind.Items)
        {
            await StoreStartModelAsync(actionKind.Key, options.Value.Model.Trim(), cancellationToken);
        }
    }

    private async Task StoreStartModelAsync(string actionKind, string model, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        if (await context.Set<AiActionModel>().AnyAsync(entry => entry.ActionKind == actionKind, cancellationToken))
        {
            return;
        }

        context.Add(
            new AiActionModel
            {
                ActionKind = actionKind,
                Provider = AiProviders.Anthropic,
                Model = model,
            }
        );
        try
        {
            await context.SaveChangesAsync(cancellationToken);
        }
        // Another instance was faster, or this is the replay of a commit whose answer was lost: either way the action has a model
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        { }
    }
}
