using System.Net.Http.Headers;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Cors.Infrastructure;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.DataProtection.KeyManagement;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Murmli.Backend.Ai.Extensions;
using Murmli.Backend.Ai.ItemRefinements;
using Murmli.Backend.Api.Accounts;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Apps;
using Murmli.Backend.Api.AuthService;
using Murmli.Backend.Api.Database;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Api.KeyRing;
using Murmli.Backend.Api.Live;
using Murmli.Backend.Api.Products;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Api.ShoppingLists;
using Murmli.Backend.Api.Subscriptions;
using Murmli.Backend.Api.Sync;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Data.Extensions;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Extensions;

namespace Murmli.Backend.Api.Extensions;

public static class HostApplicationBuilderExtensions
{
    internal static readonly TimeSpan ShutdownTimeout = TimeSpan.FromSeconds(60);

    public static void AddApi(this IHostApplicationBuilder builder)
    {
        builder.Services.Configure<HostOptions>(options => options.ShutdownTimeout = ShutdownTimeout);
        builder.AddMurmliDbContext(
            configureNpgsql: (services, npgsql) =>
            {
                var databaseOptions = services.GetRequiredService<IOptions<DatabaseOptions>>().Value;
                npgsql.EnableRetryOnFailure(databaseOptions.MaxRetryCount, databaseOptions.MaxRetryDelay, errorCodesToAdd: null);
            },
            configureConnectionString: (services, connection) =>
            {
                if (services.GetRequiredService<IOptions<DatabaseOptions>>().Value.MaxPoolSize is { } maximum)
                {
                    connection.MaxPoolSize = maximum;
                }
            }
        );
        builder
            .Services.AddOptions<DatabaseOptions>()
            .BindConfiguration(DatabaseOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.AddKeyRing();

        builder.Services.AddAuthentication().AddJwtBearer(options => options.MapInboundClaims = false);
        var authenticatedUserWithSubjectPolicy = new AuthorizationPolicyBuilder()
            .RequireAuthenticatedUser()
            .RequireClaim(JwtRegisteredClaimNames.Sub)
            .Build();
        builder
            .Services.AddAuthorizationBuilder()
            .SetDefaultPolicy(authenticatedUserWithSubjectPolicy)
            .SetFallbackPolicy(authenticatedUserWithSubjectPolicy);

        builder
            .Services.AddOptions<AuthServiceOptions>()
            .BindConfiguration(AuthServiceOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddHttpClient<AuthServiceClient>(
            (services, client) =>
            {
                var options = services.GetRequiredService<IOptions<AuthServiceOptions>>().Value;
                client.BaseAddress = options.BaseAddress;
                client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", options.Key);
                client.Timeout = TimeSpan.FromSeconds(10);
            }
        );

        builder
            .Services.AddOptions<AdminOptions>()
            .BindConfiguration(AdminOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddSingleton<IValidateOptions<AdminOptions>, AdminOptionsValidator>();
        builder.Services.AddCors();
        builder
            .Services.AddOptions<CorsOptions>()
            .Configure<IOptions<AdminOptions>>(
                (options, adminOptions) =>
                    options.AddDefaultPolicy(policy => policy.WithOrigins(adminOptions.Value.Origin!).AllowAnyHeader().AllowAnyMethod())
            );

        builder.Services.ConfigureHttpJsonOptions(options => options.SerializerOptions.NumberHandling = JsonNumberHandling.Strict);
        builder.Services.AddOpenApi();
        builder.Services.AddProblemDetails();

        builder.Services.AddSingleton(TimeProvider.System);
        builder.AddSync();
        builder.Services.AddSingleton<IValidateOptions<SyncOptions>, SyncRequestDeadlineValidator>();
        builder
            .Services.AddSyncDataType<ShoppingListType>()
            .AddSyncDataType<ShoppingListItemType>()
            .AddSyncDataType<ShoppingCategoryOrderType>()
            .AddSyncDataType<AccountSettingsType>()
            .AddSyncDataType<AccountProfileType>()
            .AddSyncDataType<AccountStatusType>();
        builder.Services.AddSyncAccountBootstrapContributor<FirstShoppingListContributor>();
        builder.Services.AddSyncAccountNameContributor<AccountProfileNameContributor>();
        builder.AddBilling();
        builder.Services.AddSyncAccountAccessSource<AccountAccessSource>();
        builder.Services.AddOptions<AccountStatusOptions>().BindConfiguration(AccountStatusOptions.SectionName);
        builder.AddAi(new RefinementCatalog(ShoppingListItemType.DataTypeName, ShoppingCatalog.Units, ShoppingCatalog.Categories));
        builder.Services.AddOptions<ItemRefinementOptions>().BindConfiguration(ItemRefinementOptions.SectionName);
        builder
            .Services.AddOptions<ShoppingListOptions>()
            .BindConfiguration(ShoppingListOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddSingleton<SyncRateLimiter>();
        builder.Services.AddSingleton<LiveConnectionRegistry>();
        builder
            .Services.AddOptions<SharingOptions>()
            .BindConfiguration(SharingOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddSingleton<IValidateOptions<SharingOptions>, SharingOptionsValidator>();
        builder.Services.AddSingleton<SharingRateLimiter>();
        builder.Services.AddSingleton<InvitationLinks>();
        builder
            .Services.AddOptions<PurchaseReportOptions>()
            .BindConfiguration(PurchaseReportOptions.SectionName)
            .ValidateDataAnnotations()
            .ValidateOnStart();
        builder.Services.AddSingleton<PurchaseReportRateLimiter>();
        builder.Services.AddSingleton<ApiTelemetry>();
        builder.Services.AddSingleton<MinimumAppVersionReader>();
        builder.Services.AddHostedService<SyncCleanupService>();
        builder.Services.AddHostedService<LiveListener>();
        builder.Services.AddHostedService<ItemRefinementService>();
        builder.Services.AddHostedService<RevenueCatService>();
        builder.Services.AddHostedService<AccountStatusService>();
        builder.Services.AddSyncCleanupContributor<StaleAccountDeletionContributor>();
        builder.Services.AddSyncCleanupContributor<CheckedItemsCleanupContributor>();
        builder.Services.AddSyncCleanupContributor<SharedSubscriptionCleanupContributor>();
        builder.Services.AddScoped<UserRegistry>();
        builder.Services.AddScoped<ProductSearch>();
        builder.Services.AddScoped<AdminAccountReader>();
        builder.Services.AddScoped<AdminAccountAiUsageReport>();
        builder.Services.AddScoped<AdminChangeLogReader>();
        builder.Services.AddScoped<AdminAccountUnits>();
        builder.Services.AddScoped<AdminRoleEditor>();
        builder.Services.AddScoped<AdminAiLockEditor>();
        builder.Services.AddScoped<AdminAccountLockEditor>();
        builder.Services.AddScoped<MinimumAppVersionEditor>();
        builder.Services.AddScoped<AiUsageReport>();
        builder.Services.AddScoped<AiModelPriceEditor>();
        builder.Services.AddScoped<SharedSubscriptionReader>();
        builder.Services.AddScoped<SharedSubscriptionInvitations>();
        builder.Services.AddScoped<SharedSubscriptionMembership>();
        builder.Services.AddScoped<SharedSubscriptionOffers>();
    }

    private static void AddKeyRing(this IHostApplicationBuilder builder)
    {
        builder.Services.AddOptions<KeyRingOptions>().BindConfiguration(KeyRingOptions.SectionName).ValidateOnStart();
        builder.Services.AddSingleton<IValidateOptions<KeyRingOptions>, KeyRingOptionsValidator>();
        builder
            .Services.AddOptions<KeyManagementOptions>()
            .Configure<IServiceScopeFactory>((options, scopeFactory) => options.XmlRepository = new KeyRingRepository(scopeFactory));
        var dataProtection = builder.Services.AddDataProtection().SetApplicationName("murmli-api");
        // Without a certificate the ring would be stored unencrypted, KeyRingOptionsValidator keeps the API from starting then
        if (KeyRingCertificate.Find(builder.Configuration[$"{KeyRingOptions.SectionName}:{nameof(KeyRingOptions.Certificate)}"]) is { } certificate)
        {
            dataProtection.ProtectKeysWithCertificate(certificate);
        }
    }
}
