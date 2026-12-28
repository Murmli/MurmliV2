using Murmli.Backend.Aspire.Configuration;
using Murmli.Backend.Aspire.ContainerImage;
using Murmli.Backend.Aspire.CustomDomain;

namespace Murmli.Backend.Aspire.Website;

public static class Extensions
{
    private const string CertificateFingerprintsKey = "Android:CertificateFingerprints";

    public static IResourceBuilder<ContainerResource> AddWebsite(this IDistributedApplicationBuilder builder)
    {
        var appleTeamId = builder.GetRequiredConfigurationValue("Apple:TeamId");
        var appleBundleIdentifier = builder.GetRequiredConfigurationValue("Apple:BundleIdentifier");
        var androidApplicationId = builder.GetRequiredConfigurationValue("Android:ApplicationId");
        var androidCertificateFingerprints = GetRequiredCertificateFingerprints(builder);

        return builder
            .AddDockerfile("website", "../../website")
            .WithBuildArg("APPLE_APP_ID", $"{appleTeamId}.{appleBundleIdentifier}")
            .WithBuildArg("ANDROID_APPLICATION_ID", androidApplicationId)
            .WithBuildArg("ANDROID_CERTIFICATE_FINGERPRINTS", string.Join(',', androidCertificateFingerprints))
            .WithHttpEndpoint(targetPort: 8080)
            .WithExternalHttpEndpoints()
            .WithHttpHealthCheck("/")
            .WithContainerImageTag()
            .WithCustomDomain()
            .PublishAsAzureContainerApp(
                (_, containerApp) =>
                {
                    // Apple's CDN gives up on the AASA file before a cold start completes
                    containerApp.Template.Scale.MinReplicas = 1;
                    containerApp.Template.Scale.MaxReplicas = 1;
                    var container = containerApp.Template.Containers.Single().Value!;
                    container.Resources.Cpu = 0.25;
                    container.Resources.Memory = "0.5Gi";
                }
            );
    }

    private static string[] GetRequiredCertificateFingerprints(IDistributedApplicationBuilder builder)
    {
        string[] fingerprints = [.. builder.Configuration.GetSection(CertificateFingerprintsKey).GetChildren().Select(child => child.Value ?? string.Empty)];
        if (fingerprints.Length == 0 || fingerprints.Any(string.IsNullOrWhiteSpace))
        {
            throw new InvalidOperationException($"The configuration value {CertificateFingerprintsKey} is not set.");
        }

        return fingerprints;
    }
}
