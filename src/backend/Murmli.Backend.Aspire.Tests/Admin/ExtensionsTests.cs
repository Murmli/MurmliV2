using Aspire.Hosting.ApplicationModel;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests.Admin;

public class ExtensionsTests
{
    private static readonly string[] ProviderIdArguments =
    [
        "--Apple:ServicesId=de.example.admin",
        "--Google:WebClientId=web-client-id.apps.googleusercontent.com",
    ];

    [Fact]
    public async Task AddAdmin_PublishMode_PassesCustomDomainsOfApiAndAuthAsBuildArguments()
    {
        var buildArguments = await GetBuildArgumentsAsync(AppHostEnvironment.PublishModeArguments);

        Assert.Equal("https://{api-custom-domain.value}", ((ReferenceExpression)buildArguments["API_ORIGIN"]!).ValueExpression);
        Assert.Equal("https://{auth-custom-domain.value}", ((ReferenceExpression)buildArguments["AUTH_ORIGIN"]!).ValueExpression);
    }

    [Fact]
    public async Task AddAdmin_RunMode_PassesProviderIdsAndTestUserSignInAsBuildArguments()
    {
        var buildArguments = await GetBuildArgumentsAsync(ProviderIdArguments);

        Assert.Equal("de.example.admin", buildArguments["APPLE_SERVICES_ID"]);
        Assert.Equal("web-client-id.apps.googleusercontent.com", buildArguments["GOOGLE_WEB_CLIENT_ID"]);
        Assert.Equal("true", buildArguments["TEST_USER_SIGN_IN"]);
    }

    [Fact]
    public async Task AddAdmin_PublishMode_PassesProviderIdsWithoutTestUserSignInAsBuildArguments()
    {
        var buildArguments = await GetBuildArgumentsAsync([.. AppHostEnvironment.PublishModeArguments, .. ProviderIdArguments]);

        Assert.Equal("de.example.admin", buildArguments["APPLE_SERVICES_ID"]);
        Assert.Equal("web-client-id.apps.googleusercontent.com", buildArguments["GOOGLE_WEB_CLIENT_ID"]);
        Assert.DoesNotContain("TEST_USER_SIGN_IN", buildArguments.Keys);
    }

    [Fact]
    public async Task AddAdmin_RunMode_PassesItsEndpointAsOriginToAuthAndApi()
    {
        var authEnvironment = await AppHostEnvironment.GetAsync("auth", []);
        var apiEnvironment = await AppHostEnvironment.GetAsync("api", []);

        Assert.Equal("{admin.bindings.http.url}", authEnvironment["ADMIN_ORIGIN"]);
        Assert.Equal("{admin.bindings.http.url}", apiEnvironment["Admin__Origin"]);
    }

    [Fact]
    public async Task AddAdmin_PublishMode_PassesItsCustomDomainAsOriginToAuthAndApi()
    {
        var authEnvironment = await AppHostEnvironment.GetAsync("auth", AppHostEnvironment.PublishModeArguments);
        var apiEnvironment = await AppHostEnvironment.GetAsync("api", AppHostEnvironment.PublishModeArguments);

        Assert.Equal("https://{admin-custom-domain.value}", authEnvironment["ADMIN_ORIGIN"]);
        Assert.Equal("https://{admin-custom-domain.value}", apiEnvironment["Admin__Origin"]);
    }

    private static async Task<Dictionary<string, object?>> GetBuildArgumentsAsync(string[] arguments)
    {
        await using var appHost = await DistributedApplicationTestingBuilder.CreateAsync<Projects.Murmli_Backend_Aspire>(
            arguments,
            TestContext.Current.CancellationToken
        );

        var admin = appHost.Resources.Single(resource => resource.Name == "admin");
        return admin.Annotations.OfType<DockerfileBuildAnnotation>().Single().BuildArguments;
    }
}
