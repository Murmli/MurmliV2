using Aspire.Hosting.Azure;
using Aspire.Hosting.JavaScript;
using Microsoft.Extensions.Configuration;
using Murmli.Backend.Aspire.Auth;
using Murmli.Backend.Aspire.Configuration;
using Murmli.Backend.Aspire.ContainerImage;
using Murmli.Backend.Aspire.CustomDomain;
using Murmli.Backend.Aspire.Telemetry;

namespace Murmli.Backend.Aspire.Api;

public static class Extensions
{
    public static IResourceBuilder<ProjectResource> AddApi(
        this IDistributedApplicationBuilder builder,
        IResourceBuilder<AzurePostgresFlexibleServerDatabaseResource> database,
        IResourceBuilder<AzureUserAssignedIdentityResource> identity,
        IResourceBuilder<AzureApplicationInsightsResource>? applicationInsights,
        IResourceBuilder<NodeAppResource> auth,
        IResourceBuilder<ParameterResource> authServiceKey
    ) =>
        builder
            .AddProject<Projects.Murmli_Backend_Api_Host>("api")
            .WithReference(database)
            .WaitFor(database)
            .WithAzureUserAssignedIdentity(identity)
            .WithTelemetry(applicationInsights)
            .WithContainerImageTag()
            .WithAuth(auth, authServiceKey)
            .WithOpenApiDocument()
            .WithInvitationLinks()
            .WithBillingDefaults()
            .WithAnthropic()
            .WithRevenueCat()
            .WithDatabasePool()
            .WithLiveSettings()
            .WithExternalHttpEndpoints()
            .WithHttpHealthCheck("/health")
            .WithCustomDomain()
            .PublishAsAzureContainerApp(
                (_, containerApp) =>
                {
                    containerApp.Template.Scale.MinReplicas = 0;
                    containerApp.Template.Scale.MaxReplicas = 1;
                    // Must stay above the API's shutdown timeout of 60 s
                    containerApp.Template.TerminationGracePeriodSeconds = 90;
                    var container = containerApp.Template.Containers.Single().Value!;
                    container.Resources.Cpu = 0.25;
                    container.Resources.Memory = "0.5Gi";
                }
            );

    private static IResourceBuilder<ProjectResource> WithOpenApiDocument(this IResourceBuilder<ProjectResource> resource)
    {
        if (resource.ApplicationBuilder.Configuration.GetValue<bool>("OpenApi:Enabled"))
        {
            resource.WithEnvironment("OpenApi__Enabled", "true");
        }

        return resource;
    }

    private static IResourceBuilder<ProjectResource> WithDatabasePool(this IResourceBuilder<ProjectResource> resource)
    {
        if (resource.ApplicationBuilder.Configuration["Database:MaxPoolSize"] is { Length: > 0 } maximum)
        {
            resource.WithEnvironment("Database__MaxPoolSize", maximum);
        }

        return resource;
    }

    private static IResourceBuilder<ProjectResource> WithLiveSettings(this IResourceBuilder<ProjectResource> resource)
    {
        foreach (var setting in (string[])["MaxConnectionsPerAccount", "ShutdownReconnectWindowSeconds"])
        {
            if (resource.ApplicationBuilder.Configuration[$"Sync:Live:{setting}"] is { Length: > 0 } value)
            {
                resource.WithEnvironment($"Sync__Live__{setting}", value);
            }
        }

        return resource;
    }

    private static IResourceBuilder<ProjectResource> WithInvitationLinks(this IResourceBuilder<ProjectResource> resource) =>
        resource.WithEnvironment(
            "Sharing__InvitationLinkBaseAddress",
            resource.ApplicationBuilder.GetRequiredConfigurationValue("Sharing:InvitationLinkBaseAddress")
        );

    private static IResourceBuilder<ProjectResource> WithBillingDefaults(this IResourceBuilder<ProjectResource> resource) =>
        resource.WithEnvironment("Billing__Defaults", resource.ApplicationBuilder.AddParameter("billing-defaults", secret: true));

    private static IResourceBuilder<ProjectResource> WithAnthropic(this IResourceBuilder<ProjectResource> resource) =>
        resource
            .WithEnvironment("Anthropic__ApiKeys", resource.ApplicationBuilder.AddParameter("anthropic-api-keys", secret: true))
            .WithEnvironment("Anthropic__Model", resource.ApplicationBuilder.AddParameter("anthropic-model", secret: true));

    private static IResourceBuilder<ProjectResource> WithRevenueCat(this IResourceBuilder<ProjectResource> resource) =>
        resource
            .WithEnvironment("RevenueCat__ApiKey", resource.ApplicationBuilder.AddParameter("revenuecat-api-key", secret: true))
            .WithEnvironment("RevenueCat__ProjectId", resource.ApplicationBuilder.AddParameter("revenuecat-project-id", secret: true))
            .WithEnvironment(
                "RevenueCat__WebhookAuthorization",
                resource.ApplicationBuilder.AddParameter("revenuecat-webhook-authorization", secret: true)
            )
            .WithEnvironment(
                "RevenueCat__WebhookSigningSecret",
                resource.ApplicationBuilder.AddParameter("revenuecat-webhook-signing-secret", secret: true)
            );
}
