using System.Net.Http.Headers;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Configuration;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Diagnostics;
using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Billing.Subscriptions;
using Murmli.Backend.Data;

namespace Murmli.Backend.Billing.Extensions;

public static class HostApplicationBuilderExtensions
{
    public static void AddBilling(this IHostApplicationBuilder builder)
    {
        builder
            .Services.AddOptions<BillingOptions>()
            .BindConfiguration(BillingOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddSingleton<IValidateOptions<BillingOptions>, BillingOptionsValidator>();
        builder.Services.AddSingleton<BillingDefaults>();
        builder.Services.AddSingleton<BillingSettingsCache>();
        builder.Services.AddScoped(provider => new BillingSettingsReader(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<BillingSettingsCache>(),
            provider.GetRequiredService<BillingDefaults>(),
            provider.GetRequiredService<ILogger<BillingSettingsReader>>()
        ));
        builder.Services.AddScoped(provider => new BillingSettingsEditor(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<BillingDefaults>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<IOptions<BillingOptions>>()
        ));
        builder.Services.AddHostedService<BillingSettingsSeeder>();
        builder.Services.AddSingleton<BillingTelemetry>();
        builder.Services.AddScoped(provider => new CreditLedger(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<BillingTelemetry>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<IOptions<BillingOptions>>()
        ));
        builder.Services.AddScoped<AccountAccessReader>();
        builder.AddRevenueCat();
    }

    private static void AddRevenueCat(this IHostApplicationBuilder builder)
    {
        builder
            .Services.AddOptions<RevenueCatOptions>()
            .BindConfiguration(RevenueCatOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder
            .Services.AddHttpClient<RevenueCatClient>(
                (services, client) =>
                {
                    var options = services.GetRequiredService<IOptions<RevenueCatOptions>>().Value;
                    client.BaseAddress = options.BaseAddress;
                    client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", options.ApiKey);
                    client.Timeout = options.RequestTimeout;
                }
            )
            // The path of every request holds the account id, which spans and the logs of the factory would show
            .ConfigurePrimaryHttpMessageHandler(() => new SocketsHttpHandler { ActivityHeadersPropagator = null })
            .RemoveAllLoggers();
        builder.Services.AddScoped(provider => new SubscriptionRefresher(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<RevenueCatClient>(),
            provider.GetRequiredService<CreditLedger>(),
            provider.GetRequiredService<BillingSettingsReader>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<ILogger<SubscriptionRefresher>>()
        ));
        builder.Services.AddScoped(provider => new RevenueCatCustomerRemover(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<RevenueCatClient>(),
            provider.GetRequiredService<BillingSettingsReader>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<ILogger<RevenueCatCustomerRemover>>()
        ));
        builder.Services.AddScoped(provider => new RevenueCatWebhook(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<BillingTelemetry>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<IOptions<RevenueCatOptions>>()
        ));
        builder.Services.AddSingleton(provider => new RevenueCatRunner(
            provider.GetRequiredService<IServiceScopeFactory>(),
            provider.GetRequiredService<BillingTelemetry>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<IOptions<RevenueCatOptions>>(),
            provider.GetRequiredService<ILogger<RevenueCatRunner>>()
        ));
    }
}
