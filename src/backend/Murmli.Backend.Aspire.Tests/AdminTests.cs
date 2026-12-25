using System.Net;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests;

[Collection<AppHostCollection>]
public sealed class AdminTests(AppHostFixture appHost) : IDisposable
{
    private readonly HttpClient adminClient = new(new SocketsHttpHandler { AllowAutoRedirect = false })
    {
        BaseAddress = appHost.App.GetEndpoint("admin", "http"),
    };

    public void Dispose() => adminClient.Dispose();

    [Fact(Timeout = 60_000)]
    public async Task GetDeepLink_AnyRequest_ReturnsAppWithNoCache()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var response = await adminClient.GetAsync("/any/page", cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("text/html", response.Content.Headers.ContentType?.MediaType);
        Assert.True(response.Headers.CacheControl?.NoCache);
        Assert.Contains("<app-root>", await response.Content.ReadAsStringAsync(cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task GetPage_AnyRequest_SetsContentSecurityPolicyWithOriginsOfApiAndAuth()
    {
        var apiOrigin = appHost.App.GetEndpoint("api", "http").GetLeftPart(UriPartial.Authority);
        var authOrigin = appHost.App.GetEndpoint("auth", "http").GetLeftPart(UriPartial.Authority);

        using var response = await adminClient.GetAsync("/", TestContext.Current.CancellationToken);

        Assert.Equal(
            $"default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src {apiOrigin} {authOrigin}; base-uri 'self'; form-action 'none'; frame-ancestors 'none'",
            Assert.Single(response.Headers.GetValues("Content-Security-Policy"))
        );
    }

    [Fact(Timeout = 60_000)]
    public async Task GetPage_AnyRequest_ForbidsIndexing()
    {
        using var response = await adminClient.GetAsync("/", TestContext.Current.CancellationToken);

        Assert.Equal("noindex", Assert.Single(response.Headers.GetValues("X-Robots-Tag")));
    }

    [Fact(Timeout = 60_000)]
    public async Task GetMissingScript_AnyRequest_ReturnsNotFoundWithContentSecurityPolicy()
    {
        using var response = await adminClient.GetAsync("/main-ABCDEFGH.js", TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
        Assert.True(response.Headers.Contains("Content-Security-Policy"));
    }
}
