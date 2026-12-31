using Aspire.Hosting.Azure;
using Aspire.Hosting.JavaScript;
using Murmli.Backend.Aspire.Configuration;
using Murmli.Backend.Aspire.ContainerImage;
using Murmli.Backend.Aspire.CustomDomain;
using Murmli.Backend.Aspire.Telemetry;

namespace Murmli.Backend.Aspire.Auth;

public static class Extensions
{
    private const string JwtAudience = "murmli-api";

    private const string SeedUserId = "local-test-user";

    public static IResourceBuilder<ParameterResource> AddBetterAuthSecret(this IDistributedApplicationBuilder builder) =>
        builder.AddParameter("better-auth-secret", secret: true);

    public static IResourceBuilder<ParameterResource> AddAuthServiceKey(this IDistributedApplicationBuilder builder) =>
        builder.AddParameter("auth-service-key", secret: true);

    public static IResourceBuilder<NodeAppResource> AddAuth(
        this IDistributedApplicationBuilder builder,
        IResourceBuilder<AzurePostgresFlexibleServerDatabaseResource> database,
        IResourceBuilder<AzureUserAssignedIdentityResource> identity,
        IResourceBuilder<AzureApplicationInsightsResource>? applicationInsights,
        IResourceBuilder<ParameterResource> betterAuthSecret,
        IResourceBuilder<ParameterResource> serviceKey
    )
    {
        var appleBundleIdentifier = builder.GetRequiredConfigurationValue("Apple:BundleIdentifier");
        var appleServicesId = builder.GetRequiredConfigurationValue("Apple:ServicesId");
        var appleTeamId = builder.GetRequiredConfigurationValue("Apple:TeamId");
        var googleWebClientId = builder.GetRequiredConfigurationValue("Google:WebClientId");

        var auth = builder
            .AddNodeApp("auth", "../../auth", "src/main.ts")
            // Fixed locally so local clients (Bruno, the app's local flavor) have a stable address
            .WithHttpEndpoint(port: builder.ExecutionContext.IsRunMode ? 5021 : null, env: "PORT")
            .WithExternalHttpEndpoints()
            .WithHttpHealthCheck("/health")
            .WithCustomDomain()
            .WithReference(database)
            .WaitFor(database)
            .WithAzureUserAssignedIdentity(identity)
            .WithTelemetry(applicationInsights)
            .WithContainerImageTag()
            .WithEnvironment("BETTER_AUTH_SECRET", betterAuthSecret)
            .WithEnvironment("AUTH_SERVICE_KEY", serviceKey)
            .WithEnvironment("JWT_AUDIENCE", JwtAudience)
            .WithEnvironment("APPLE_BUNDLE_IDENTIFIER", appleBundleIdentifier)
            .WithEnvironment("APPLE_SERVICES_ID", appleServicesId)
            .WithEnvironment("APPLE_TEAM_ID", appleTeamId)
            .WithEnvironment("SIGN_IN_WITH_APPLE_KEY", builder.AddOptionalSecretParameter("sign-in-with-apple-key"))
            .WithEnvironment("SIGN_IN_WITH_APPLE_KEY_ID", builder.AddOptionalSecretParameter("sign-in-with-apple-key-id"))
            .WithEnvironment("GOOGLE_WEB_CLIENT_ID", googleWebClientId)
            .WithEnvironment("INITIAL_ADMINS", builder.AddOptionalSecretParameter("initial-admins"))
            .PublishAsAzureContainerApp(
                (_, containerApp) =>
                {
                    containerApp.Template.Scale.MinReplicas = 0;
                    containerApp.Template.Scale.MaxReplicas = 1;
                    var container = containerApp.Template.Containers.Single().Value!;
                    container.Resources.Cpu = 0.25;
                    container.Resources.Memory = "0.5Gi";
                }
            );
        auth.WithEnvironment("BETTER_AUTH_URL", auth.GetPublicUrl());

        if (builder.ExecutionContext.IsPublishMode)
        {
            // Publish only, in run mode the installer would remove biome and tsc from node_modules
            auth.WithEnvironment("PGUSER", identity.Resource.PrincipalName).WithNpm(installArgs: ["--omit=dev"]);
        }
        else
        {
            // Users in Azure are created by hand, only local runs and tests get a known user
            auth.WithEnvironment("SEED_USER_ID", SeedUserId)
                .WithEnvironment("SEED_USER_EMAIL", "test@murmli.de")
                .WithEnvironment("SEED_USER_PASSWORD", "password");
        }

        return auth;
    }

    public static IResourceBuilder<ProjectResource> WithAuth(
        this IResourceBuilder<ProjectResource> api,
        IResourceBuilder<NodeAppResource> auth,
        IResourceBuilder<ParameterResource> serviceKey
    )
    {
        var issuer = auth.GetPublicUrl();
        api.WithEnvironment("Authentication__Schemes__Bearer__MetadataAddress", $"{issuer}/.well-known/openid-configuration")
            .WithEnvironment("Authentication__Schemes__Bearer__ValidIssuer", issuer)
            .WithEnvironment("Authentication__Schemes__Bearer__ValidAudiences__0", JwtAudience)
            // Calls from the API skip the custom domain, so they keep working without its certificate
            .WithEnvironment("AuthService__BaseAddress", auth.GetEndpoint("http"))
            .WithEnvironment("AuthService__Key", serviceKey)
            .WaitFor(auth);
        // No WaitFor back: the API already waits for auth
        auth.WithEnvironment("API_URL", api.GetEndpoint("http"));

        if (api.ApplicationBuilder.ExecutionContext.IsRunMode)
        {
            // Locally the auth service serves plain http, which JwtBearer refuses for metadata by default
            api.WithEnvironment("Authentication__Schemes__Bearer__RequireHttpsMetadata", "false")
                .WithEnvironment("Admin__LocalTestUserId", SeedUserId);
        }

        return api;
    }
}
