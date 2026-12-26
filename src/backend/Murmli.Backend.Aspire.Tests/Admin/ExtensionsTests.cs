using Aspire.Hosting.ApplicationModel;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests.Admin;

public class ExtensionsTests
{
    [Fact]
    public async Task AddAdmin_PublishMode_PassesCustomDomainsOfApiAndAuthAsBuildArguments()
    {
        await using var appHost = await AppHostEnvironment.CreatePublishModeAppHostAsync([]);

        var admin = appHost.Resources.Single(resource => resource.Name == "admin");
        var buildArguments = admin.Annotations.OfType<DockerfileBuildAnnotation>().Single().BuildArguments;
        Assert.Equal("https://{api-custom-domain.value}", ((ReferenceExpression)buildArguments["API_ORIGIN"]!).ValueExpression);
        Assert.Equal("https://{auth-custom-domain.value}", ((ReferenceExpression)buildArguments["AUTH_ORIGIN"]!).ValueExpression);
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
}
