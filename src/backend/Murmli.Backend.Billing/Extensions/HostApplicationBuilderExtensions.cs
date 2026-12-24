using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Configuration;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Diagnostics;
using Murmli.Backend.Billing.Settings;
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
        builder.Services.AddHostedService<BillingSettingsSeeder>();
        builder.Services.AddSingleton<BillingTelemetry>();
        builder.Services.AddScoped(provider => new CreditLedger(
            provider.GetRequiredService<MurmliDbContext>(),
            provider.GetRequiredService<BillingTelemetry>(),
            provider.GetRequiredService<TimeProvider>(),
            provider.GetRequiredService<IOptions<BillingOptions>>()
        ));
    }
}
