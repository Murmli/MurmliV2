using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Http;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Extensions;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.Cleanup;
using Murmli.Backend.Sync.Extensions;
using Murmli.Backend.Sync.Writing;
using Murmli.Backend.Telemetry.Extensions;
using OpenTelemetry;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;
using OpenTelemetry.Trace;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class ApiHost : IAsyncDisposable
{
    public const string AuthServiceKey = "test-service-key";

    public const string BillingDefaults = """
        {"StartingCredits":4711,"RefineShoppingListItemPrice":7,"RenewalTolerance":"01:30:00","DepletionTolerance":"00:45:00","RevenueCatEventRetention":"2.00:00:00","RevenueCatDeletionRetention":"3.00:00:00","SharedSubscriptionMaximumPersons":3,"SharedSubscriptionInvitationLifetime":"5.00:00:00","SharedSubscriptionJoinLifetime":"2.00:00:00","SubscriptionQuota.prodtest":50,"SubscriptionShareable.prodtest":true}
        """;

    public const string RevenueCatApiKey = "test-revenuecat-key";

    public const string WebhookAuthorization = "test-webhook-authorization";

    public const string WebhookSigningSecret = "test-webhook-secret";

    public const string AiProviderApiKeys = "test-api-key-1,test-api-key-2";

    public const string AiProviderModel = "test-model";

    public const string AdminOrigin = "https://admin.test";

    public const string FailingEndpointPath = "/failure";

    public const string FailingEndpointMessage = "The endpoint failed on purpose.";

    public const string ExplicitlyAuthorizedEndpointPath = "/explicitly-authorized";

    // Npgsql only writes UTC values to timestamp with time zone
    public static readonly DateTimeOffset ClockStart = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);

    private const string RevenueCatClientName = "RevenueCatClient";

    private static readonly TimeSpan MetricTimeout = TimeSpan.FromSeconds(10);

    private static readonly TimeSpan MetricPollInterval = TimeSpan.FromMilliseconds(50);

    private static readonly TimeSpan ConditionTimeout = TimeSpan.FromSeconds(20);

    private static readonly TimeSpan ConditionClockStep = TimeSpan.FromSeconds(2);

    private readonly WebApplication application;

    private ApiHost(
        WebApplication application,
        HttpClient httpClient,
        FakeTimeProvider timeProvider,
        AuthServiceHttpMessageHandler authService,
        AiProviderHttpMessageHandler aiProvider,
        RevenueCatHttpMessageHandler revenueCat,
        AccountAccessControl accountAccess
    )
    {
        this.application = application;
        HttpClient = httpClient;
        TimeProvider = timeProvider;
        AuthService = authService;
        AiProvider = aiProvider;
        RevenueCat = revenueCat;
        AccountAccess = accountAccess;
    }

    public static IReadOnlyDictionary<string, string?> RequiredConfiguration { get; } =
        new Dictionary<string, string?>
        {
            ["AuthService:BaseAddress"] = "http://auth.test",
            ["AuthService:Key"] = AuthServiceKey,
            ["Billing:Defaults"] = BillingDefaults,
            ["Anthropic:ApiKeys"] = AiProviderApiKeys,
            ["Anthropic:Model"] = AiProviderModel,
            ["RevenueCat:ApiKey"] = RevenueCatApiKey,
            ["RevenueCat:ProjectId"] = RevenueCatHttpMessageHandler.ProjectId,
            ["RevenueCat:WebhookAuthorization"] = WebhookAuthorization,
            ["RevenueCat:WebhookSigningSecret"] = WebhookSigningSecret,
            ["Sharing:InvitationLinkBaseAddress"] = "https://invite.test",
            ["Admin:Origin"] = AdminOrigin,
            ["DataProtection:Certificate"] = TestCertificates.CreateWithRsaKey(),
        };

    public HttpClient HttpClient { get; }

    public FakeTimeProvider TimeProvider { get; }

    public AuthServiceHttpMessageHandler AuthService { get; }

    public AiProviderHttpMessageHandler AiProvider { get; }

    public RevenueCatHttpMessageHandler RevenueCat { get; }

    public AccountAccessControl AccountAccess { get; }

    public IServiceProvider Services => application.Services;

    public static async Task<ApiHost> StartAsync(
        string connectionString,
        IReadOnlyDictionary<string, string?>? additionalConfiguration = null,
        bool mapFailingEndpoint = false,
        ICollection<Activity>? activities = null,
        ICollection<LogRecord>? logRecords = null,
        bool mapExplicitlyAuthorizedEndpoint = false,
        bool testDataTypes = false,
        FakeTimeProvider? timeProvider = null,
        bool waitingCleanupContributor = false,
        bool testCleanupContributors = false,
        ICollection<SyncCleanupContext>? cleanupContexts = null,
        bool invalidBootstrapContributor = false,
        ICollection<MetricSnapshot>? metricSnapshots = null,
        bool disturbedCleanupContributor = false,
        CancellationTokenSource? cleanupCancellation = null,
        AiProviderHttpMessageHandler? aiProvider = null,
        Action<IServiceCollection>? configureServices = null,
        IInterceptor? interceptor = null,
        RevenueCatHttpMessageHandler? revenueCat = null,
        bool usesRealRevenueCatHandler = false,
        AccountAccessControl? accountAccess = null,
        bool usesRealAccountAccess = false,
        string? environmentName = null
    )
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var builder = WebApplication.CreateBuilder(
            new WebApplicationOptions { EnvironmentName = environmentName ?? Environments.Production }
        );
        builder.WebHost.UseUrls("http://127.0.0.1:0");
        builder.Configuration.AddInMemoryCollection(RequiredConfiguration);
        builder.Configuration.AddInMemoryCollection(
            new Dictionary<string, string?>
            {
                ["ConnectionStrings:murmli"] = connectionString,
                ["Authentication:Schemes:Bearer:ValidIssuer"] = TestTokens.Issuer,
                ["Authentication:Schemes:Bearer:ValidAudiences:0"] = TestTokens.Audience,
                ["Authentication:Schemes:Bearer:SigningKeys:0:Issuer"] = TestTokens.Issuer,
                ["Authentication:Schemes:Bearer:SigningKeys:0:Value"] = TestTokens.SigningKeyBase64,
                ["ItemRefinement:Enabled"] = "false",
                ["AccountStatus:BackgroundEnabled"] = "false",
                ["RevenueCat:ReconciliationInterval"] = "01:00:00",
                ["RevenueCat:BackgroundEnabled"] = "false",
                ["PurchaseReports:PerAccountPerMinute"] = "1000000",
                ["Sync:Cleanup:Enabled"] = "false",
                ["Sync:RateLimits:DeviceRequestsPerMinute"] = "1000000",
                ["Sync:RateLimits:AccountRequestsPerMinute"] = "1000000",
                ["Sync:RateLimits:AccountCommandsPerHour"] = "100000000",
                ["Sync:RateLimits:LiveConnectsPerDevicePerMinute"] = "1000000",
                ["Sync:Live:MaxConnectionsPerAccount"] = "1000",
                ["Sync:MaxDisplayNameChangesPerDay"] = "1000",
                ["Sharing:RateLimits:InvitationsPerHour"] = "1000000",
                ["Sharing:RateLimits:InvitationUsesPerMinute"] = "1000000",
                ["Sharing:RateLimits:OperationsPerMinute"] = "1000000",
            }
        );
        builder.Configuration.AddInMemoryCollection(additionalConfiguration);
        builder.AddTelemetry();
        builder.AddApi();
        accountAccess ??= new AccountAccessControl();
        if (!usesRealAccountAccess)
        {
            builder.Services.RemoveAll<ISyncAccountAccessSource>();
            builder.Services.AddSingleton(accountAccess).AddSyncAccountAccessSource<ControlledAccountAccessSource>();
        }

        configureServices?.Invoke(builder.Services);
        if (interceptor is not null)
        {
            builder.Services.ConfigureDbContext<MurmliDbContext>(options => options.AddInterceptors(interceptor));
        }

        if (testDataTypes)
        {
            builder.Services.ConfigureDbContext<MurmliDbContext>(options =>
                options.ReplaceService<IModelCustomizer, SyncTestModelCustomizer>()
            );
            builder
                .Services.AddSyncDataType<TestNoteType>()
                .AddSyncDataType<TestBoardType>()
                .AddSyncDataType<TestCardType>()
                .AddSyncDataType<TestPreferenceType>();
        }

        if (waitingCleanupContributor)
        {
            builder.Services.AddSyncCleanupContributor<WaitingCleanupContributor>();
        }

        if (testCleanupContributors)
        {
            builder.Services.AddSyncCleanupContributor<ThrowingCleanupContributor>().AddSyncCleanupContributor<ConstantCleanupContributor>();
        }

        if (cleanupContexts is not null)
        {
            builder.Services.AddSingleton(cleanupContexts).AddSyncCleanupContributor<RecordingCleanupContributor>();
        }

        if (disturbedCleanupContributor)
        {
            builder.Services.AddSyncCleanupContributor<DisturbedCleanupContributor>();
        }

        if (cleanupCancellation is not null)
        {
            builder.Services.AddSingleton(cleanupCancellation).AddSyncCleanupContributor<CancellingCleanupContributor>();
        }

        if (invalidBootstrapContributor)
        {
            builder.Services.AddSyncAccountBootstrapContributor<InvalidBootstrapContributor>();
        }

        if (activities is not null)
        {
            builder.Services.ConfigureOpenTelemetryTracerProvider(tracing => tracing.AddInMemoryExporter(activities));
        }

        if (logRecords is not null)
        {
            builder.Services.ConfigureOpenTelemetryLoggerProvider(logging => logging.AddInMemoryExporter(logRecords));
        }

        if (metricSnapshots is not null)
        {
            // Delta temporality: every export holds only the measurements since the previous one, so FlushMetrics separates setup from the measured requests
            builder.Services.ConfigureOpenTelemetryMeterProvider(metrics =>
                metrics.AddInMemoryExporter(metricSnapshots, reader => reader.TemporalityPreference = MetricReaderTemporalityPreference.Delta)
            );
        }

        timeProvider ??= new FakeTimeProvider(ClockStart);
        builder.Services.AddSingleton<TimeProvider>(timeProvider);
        var authService = new AuthServiceHttpMessageHandler();
        builder.Services.ConfigureAll<HttpClientFactoryOptions>(options =>
            options.HttpMessageHandlerBuilderActions.Add(handlerBuilder =>
            {
                if (handlerBuilder.Name != RevenueCatClientName)
                {
                    handlerBuilder.PrimaryHandler = authService;
                }
            })
        );
        aiProvider ??= new AiProviderHttpMessageHandler();
        // Must follow ConfigureAll above, the last assignment of the primary handler wins
        builder.Services.AddHttpClient("Anthropic").ConfigurePrimaryHttpMessageHandler(() => aiProvider);
        revenueCat ??= new RevenueCatHttpMessageHandler();
        if (!usesRealRevenueCatHandler)
        {
            builder.Services.AddHttpClient(RevenueCatClientName).ConfigurePrimaryHttpMessageHandler(() => revenueCat);
        }

        var application = builder.Build();
        await application.MigrateDatabaseAsync(cancellationToken);
        if (testDataTypes)
        {
            await using var scope = application.Services.CreateAsyncScope();
            await scope
                .ServiceProvider.GetRequiredService<MurmliDbContext>()
                .Database.ExecuteSqlRawAsync(SyncTestSchema.Ddl, cancellationToken);
        }

        application.UseApi();
        if (mapFailingEndpoint)
        {
            application.MapGet(FailingEndpointPath, void () => throw new InvalidOperationException(FailingEndpointMessage));
        }

        if (mapExplicitlyAuthorizedEndpoint)
        {
            application.MapGet(ExplicitlyAuthorizedEndpointPath, () => TypedResults.Ok()).RequireAuthorization();
        }

        // Changes committed before the first LISTEN would reach no stream, and the nudge after it would surprise a test that opened one meanwhile
        var administration = new DatabaseAdministration(connectionString);
        int listeningLiveListeners;
        // Keeps the spans of these queries out of tests that count the spans of their database
        using (SuppressInstrumentationScope.Begin())
        {
            listeningLiveListeners = await administration.CountListeningLiveListenersAsync();
        }

        await application.StartAsync(cancellationToken);
        using (SuppressInstrumentationScope.Begin())
        {
            await administration.WaitForListeningLiveListenersAsync(listeningLiveListeners + 1);
        }

        return new ApiHost(
            application,
            // A live stream disposed between two reads closes its connection at once instead of draining it for up to two seconds
            new HttpClient(new SocketsHttpHandler { ResponseDrainTimeout = TimeSpan.Zero }) { BaseAddress = new Uri(application.Urls.Single()) },
            timeProvider,
            authService,
            aiProvider,
            revenueCat,
            accountAccess
        );
    }

    // Every mapped endpoint, with an ID nobody has in place of each route parameter
    public IReadOnlyList<(HttpMethod Method, string Path)> ReadOperations() =>
        [
            .. Services
                .GetRequiredService<EndpointDataSource>()
                .Endpoints.OfType<RouteEndpoint>()
                .SelectMany(endpoint =>
                    (endpoint.Metadata.GetMetadata<IHttpMethodMetadata>()?.HttpMethods ?? [HttpMethods.Get]).Select(method =>
                        (new HttpMethod(method), Regex.Replace(endpoint.RoutePattern.RawText!, @"\{[^}]+\}", Guid.NewGuid().ToString()))
                    )
                ),
        ];

    public async Task<Guid> GetMeAsync(string authUserId) => (await GetUserAsync(authUserId)).Id;

    public async Task<UserResponse> GetUserAsync(string authUserId)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/v1/users/me");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(authUserId));
        using var response = await HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var user = await response.Content.ReadFromJsonAsync<UserResponse>(TestContext.Current.CancellationToken);
        return Assert.IsType<UserResponse>(user);
    }

    public async Task<HttpStatusCode> DeleteMeAsync(string authUserId)
    {
        using var request = new HttpRequestMessage(HttpMethod.Delete, "/v1/users/me");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(authUserId));
        using var response = await HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
        return response.StatusCode;
    }

    public async Task<SyncServerWriteResult> WriteAsServerAsync(SyncServerCommand command)
    {
        await using var scope = application.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<SyncServerWriter>().WriteAsync(command, TestContext.Current.CancellationToken);
    }

    public async Task<T> QueryDatabaseAsync<T>(Func<MurmliDbContext, Task<T>> query)
    {
        await using var scope = application.Services.CreateAsyncScope();
        return await query(scope.ServiceProvider.GetRequiredService<MurmliDbContext>());
    }

    public void FlushMetrics() => Assert.True(Services.GetRequiredService<MeterProvider>().ForceFlush());

    public async Task WaitForMetricsAsync(Func<bool> condition)
    {
        var start = Stopwatch.GetTimestamp();
        while (true)
        {
            FlushMetrics();
            if (condition())
            {
                return;
            }

            Assert.True(Stopwatch.GetElapsedTime(start) < MetricTimeout, $"The expected metrics did not arrive within {MetricTimeout.TotalSeconds} seconds.");
            await Task.Delay(MetricPollInterval, TestContext.Current.CancellationToken);
        }
    }

    // Moves the clock on in steps, by default in those of AccountStatusService
    public async Task WaitUntilAsync(Func<Task<bool>> condition, TimeSpan? step = null)
    {
        var start = Stopwatch.GetTimestamp();
        while (!await condition())
        {
            Assert.True(Stopwatch.GetElapsedTime(start) < ConditionTimeout, $"The condition did not hold within {ConditionTimeout.TotalSeconds} seconds.");
            TimeProvider.Advance(step ?? ConditionClockStep);
            await Task.Delay(TimeSpan.FromMilliseconds(20), TestContext.Current.CancellationToken);
        }
    }

    public async ValueTask DisposeAsync()
    {
        HttpClient.Dispose();
        // Request spans end only after the response, a graceful stop lets them reach the exporters before disposal
        await application.StopAsync(TestContext.Current.CancellationToken);
        await application.DisposeAsync();
        AuthService.Dispose();
    }
}
