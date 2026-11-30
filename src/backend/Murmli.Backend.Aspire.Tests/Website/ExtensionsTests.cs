using Aspire.Hosting.ApplicationModel;

namespace Murmli.Backend.Aspire.Tests.Website;

public class ExtensionsTests
{
    [Fact]
    public async Task AddWebsite_ConfigurationSet_PassesValuesAsBuildArguments()
    {
        var buildArguments = await GetBuildArgumentsAsync(
            [
                "--Apple:TeamId=TEAM123456",
                "--Apple:BundleIdentifier=de.example.app",
                "--Android:ApplicationId=de.example.android",
                // Command-line arguments override the three entries of appsettings.Development.json but cannot remove any
                "--Android:CertificateFingerprints:0=AA:AA",
                "--Android:CertificateFingerprints:1=BB:BB",
                "--Android:CertificateFingerprints:2=CC:CC",
            ]
        );

        Assert.Equal("TEAM123456.de.example.app", buildArguments["APPLE_APP_ID"]);
        Assert.Equal("de.example.android", buildArguments["ANDROID_APPLICATION_ID"]);
        Assert.Equal("AA:AA,BB:BB,CC:CC", buildArguments["ANDROID_CERTIFICATE_FINGERPRINTS"]);
    }

    [Fact]
    public async Task AddWebsite_AppleTeamIdEmpty_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => GetBuildArgumentsAsync(["--Apple:TeamId="]));

        Assert.Contains("Apple:TeamId", exception.Message);
    }

    [Fact]
    public async Task AddWebsite_AndroidApplicationIdEmpty_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => GetBuildArgumentsAsync(["--Android:ApplicationId="]));

        Assert.Contains("Android:ApplicationId", exception.Message);
    }

    [Fact]
    public async Task AddWebsite_CertificateFingerprintEmpty_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => GetBuildArgumentsAsync(["--Android:CertificateFingerprints:1="]));

        Assert.Contains("Android:CertificateFingerprints", exception.Message);
    }

    private static async Task<Dictionary<string, object?>> GetBuildArgumentsAsync(string[] arguments)
    {
        await using var appHost = await DistributedApplicationTestingBuilder.CreateAsync<Projects.Murmli_Backend_Aspire>(
            arguments,
            TestContext.Current.CancellationToken
        );

        var website = appHost.Resources.Single(resource => resource.Name == "website");
        return website.Annotations.OfType<DockerfileBuildAnnotation>().Single().BuildArguments;
    }
}
