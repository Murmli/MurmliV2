using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests;

[Collection<AppHostCollection>]
public sealed class WebsiteTests(AppHostFixture appHost) : IDisposable
{
    private const string ContentSecurityPolicy =
        "default-src 'none'; img-src 'self'; style-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";

    private readonly IConfiguration configuration = appHost.App.Services.GetRequiredService<IConfiguration>();

    private readonly HttpClient websiteClient = new(new SocketsHttpHandler { AllowAutoRedirect = false })
    {
        BaseAddress = appHost.App.GetEndpoint("website", "http"),
    };

    public void Dispose() => websiteClient.Dispose();

    [Fact(Timeout = 60_000)]
    public async Task GetAppleAppSiteAssociation_AppConfigured_MapsInviteToApp()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var response = await websiteClient.GetAsync("/.well-known/apple-app-site-association", cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("application/json", response.Content.Headers.ContentType?.MediaType);
        Assert.Null(response.Headers.Location);
        var association = await response.Content.ReadFromJsonAsync<JsonElement>(cancellationToken);
        var details = Assert.Single(association.GetProperty("applinks").GetProperty("details").EnumerateArray());
        Assert.Equal(
            $"{configuration["Apple:TeamId"]}.{configuration["Apple:BundleIdentifier"]}",
            Assert.Single(details.GetProperty("appIDs").EnumerateArray()).GetString()
        );
        Assert.Equal([new Dictionary<string, string> { ["/"] = "/invite" }], details.GetProperty("components").Deserialize<Dictionary<string, string>[]>());
    }

    [Fact(Timeout = 60_000)]
    public async Task GetAssetLinks_AppConfigured_GrantsAppWithItsCertificateFingerprints()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var response = await websiteClient.GetAsync("/.well-known/assetlinks.json", cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("application/json", response.Content.Headers.ContentType?.MediaType);
        var assetLinks = await response.Content.ReadFromJsonAsync<JsonElement>(cancellationToken);
        var target = Assert.Single(assetLinks.EnumerateArray()).GetProperty("target");
        Assert.Equal(configuration["Android:ApplicationId"], target.GetProperty("package_name").GetString());
        Assert.Equal(
            configuration.GetSection("Android:CertificateFingerprints").GetChildren().Select(child => child.Value),
            target.GetProperty("sha256_cert_fingerprints").Deserialize<string[]>()
        );
    }

    [Theory(Timeout = 60_000)]
    [InlineData("/", "de-DE,de;q=0.9", "de")]
    [InlineData("/", "en-US,en;q=0.9", "en")]
    [InlineData("/", "fr-FR", "en")]
    [InlineData("/invite", "de-DE,de;q=0.9", "de")]
    [InlineData("/invite", "en-US,en;q=0.9", "en")]
    [InlineData("/invite", "fr-FR", "en")]
    [InlineData("/invite/", "de-DE,de;q=0.9", "de")]
    [InlineData("/invite/", "en-US,en;q=0.9", "en")]
    [InlineData("/invite/", "fr-FR", "en")]
    public async Task GetPage_AcceptLanguageGiven_ServesMatchingLanguageWithoutRedirect(string path, string acceptLanguage, string expectedLanguage)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var otherLanguageRequest = new HttpRequestMessage(HttpMethod.Get, path);
        otherLanguageRequest.Headers.AcceptLanguage.ParseAdd(expectedLanguage == "de" ? "en-US,en;q=0.9" : "de-DE,de;q=0.9");
        using var otherLanguageResponse = await websiteClient.SendAsync(otherLanguageRequest, cancellationToken);
        using var request = new HttpRequestMessage(HttpMethod.Get, path);
        request.Headers.AcceptLanguage.ParseAdd(acceptLanguage);
        request.Headers.IfModifiedSince = otherLanguageResponse.Content.Headers.LastModified;

        using var response = await websiteClient.SendAsync(request, cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Null(response.Headers.Location);
        Assert.Contains($"<html lang=\"{expectedLanguage}\">", await response.Content.ReadAsStringAsync(cancellationToken));
        Assert.Contains("Accept-Language", response.Headers.Vary);
        Assert.Equal([expectedLanguage], response.Content.Headers.ContentLanguage);
        Assert.Null(response.Headers.ETag);
    }

    [Fact(Timeout = 60_000)]
    public async Task GetInvite_AnyRequest_SetsContentSecurityPolicyAndNoReferrer()
    {
        using var response = await websiteClient.GetAsync("/invite", TestContext.Current.CancellationToken);

        Assert.Equal(ContentSecurityPolicy, Assert.Single(response.Headers.GetValues("Content-Security-Policy")));
        Assert.Equal("no-referrer", Assert.Single(response.Headers.GetValues("Referrer-Policy")));
    }

    [Fact(Timeout = 60_000)]
    public async Task GetUnknownPath_AnyRequest_ReturnsNotFoundWithContentSecurityPolicy()
    {
        using var response = await websiteClient.GetAsync("/missing", TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
        Assert.Equal(ContentSecurityPolicy, Assert.Single(response.Headers.GetValues("Content-Security-Policy")));
    }
}
