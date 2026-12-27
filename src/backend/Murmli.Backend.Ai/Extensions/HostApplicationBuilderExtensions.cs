using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.Diagnostics;
using Murmli.Backend.Ai.ItemRefinements;
using Murmli.Backend.Ai.Providers;
using Murmli.Backend.Ai.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Telemetry.Extensions;

namespace Murmli.Backend.Ai.Extensions;

public static class HostApplicationBuilderExtensions
{
    public static void AddAi(this IHostApplicationBuilder builder, RefinementCatalog catalog)
    {
        var recordsContent = builder.Configuration.RecordsSensitiveData();
        builder
            .Services.AddOptions<AnthropicOptions>()
            .BindConfiguration(AnthropicOptions.SectionName)
            .Configure(options => options.RecordsContent = recordsContent)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddSingleton(provider => new ConfiguredModel(provider.GetRequiredService<IOptions<AnthropicOptions>>().Value.Model!));
        builder.Services.AddHttpClient(AnthropicOptions.HttpClientName, client => client.Timeout = Timeout.InfiniteTimeSpan);
        builder.Services.AddSingleton<AiTelemetry>();
        builder.Services.AddSingleton<AiKeyProtector>();
        builder.Services.AddSingleton<AiSettingsReader>();
        builder.Services.AddHostedService<AiSettingsSeeder>();
        builder.Services.AddSingleton<IAiProvider, AnthropicProvider>();
        builder.Services.AddScoped(provider => new AiKeyEditor(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<IAiProvider>(),
            provider.GetRequiredService<AiKeyProtector>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<IOptions<SyncOptions>>()
        ));
        builder.Services.AddSingleton(provider => new ItemRefinementRunner(
            provider.GetRequiredService<IServiceScopeFactory>(),
            new ItemRefiner(provider.GetRequiredService<IAiProvider>(), catalog),
            catalog,
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<ILogger<ItemRefinementRunner>>()
        ));
    }
}
