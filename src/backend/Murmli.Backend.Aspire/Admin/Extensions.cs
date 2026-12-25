using Aspire.Hosting.JavaScript;
using Murmli.Backend.Aspire.Configuration;
using Murmli.Backend.Aspire.ContainerImage;
using Murmli.Backend.Aspire.CustomDomain;

namespace Murmli.Backend.Aspire.Admin;

public static class Extensions
{
    public static IResourceBuilder<ContainerResource> AddAdmin(
        this IDistributedApplicationBuilder builder,
        IResourceBuilder<ProjectResource> api,
        IResourceBuilder<NodeAppResource> auth
    )
    {
        var admin = builder
            .AddDockerfile("admin", "../../admin")
            .WithBuildArg("API_ORIGIN", api.GetPublicUrl())
            .WithBuildArg("AUTH_ORIGIN", auth.GetPublicUrl())
            .WithBuildArg("APPLE_SERVICES_ID", builder.GetRequiredConfigurationValue("Apple:ServicesId"))
            .WithBuildArg("GOOGLE_WEB_CLIENT_ID", builder.GetRequiredConfigurationValue("Google:WebClientId"))
            // Fixed locally so the admin area has a stable address in the browser
            .WithHttpEndpoint(port: builder.ExecutionContext.IsRunMode ? 5022 : null, targetPort: 8080)
            .WithExternalHttpEndpoints()
            .WithHttpHealthCheck("/")
            .WithContainerImageTag()
            .WithCustomDomain()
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

        if (builder.ExecutionContext.IsRunMode)
        {
            // Only in run mode auth has the test user
            admin.WithBuildArg("TEST_USER_SIGN_IN", "true");
        }

        var origin = admin.GetPublicUrl();
        auth.WithEnvironment("ADMIN_ORIGIN", origin);
        api.WithEnvironment("Admin__Origin", origin);

        return admin;
    }
}
