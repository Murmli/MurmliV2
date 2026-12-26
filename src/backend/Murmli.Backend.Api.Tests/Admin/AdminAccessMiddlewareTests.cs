using System.Net;
using System.Net.Http.Headers;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Routing;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminAccessMiddlewareTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AdminPath = "/v1/admin";

    private const string AccessPath = "/v1/admin/access";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task InvokeAsync_EveryAdminEndpoint_RequiresTokenAndAdminAccess()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var operations = ReadAdminOperations(api);

        Assert.NotEmpty(operations);
        await Assert.AllAsync(
            operations,
            async operation =>
            {
                using var anonymousRequest = new HttpRequestMessage(operation.Method, operation.Path);
                using var anonymousResponse = await api.HttpClient.SendAsync(anonymousRequest, TestContext.Current.CancellationToken);
                Assert.Equal(HttpStatusCode.Unauthorized, anonymousResponse.StatusCode);

                using var response = await device.SendAuthorizedAsync(operation.Method, operation.Path);
                await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.AdminAccessMissing);
            }
        );
    }

    [Theory]
    [InlineData("GET", AdminPath)]
    [InlineData("GET", "/v1/admin/unknown")]
    [InlineData("POST", AccessPath)]
    public async Task InvokeAsync_UnmappedAdminPathWithoutAdminAccess_ReturnsForbidden(string method, string path)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        using var response = await device.SendAuthorizedAsync(new HttpMethod(method), path);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.AdminAccessMissing);
    }

    [Theory]
    [InlineData("/V1/ADMIN/ACCESS", HttpStatusCode.Forbidden, HttpStatusCode.NoContent)]
    [InlineData("/v1/%61dmin/access", HttpStatusCode.Forbidden, HttpStatusCode.NoContent)]
    [InlineData("/v1/users/%2E%2E/admin/access", HttpStatusCode.Forbidden, HttpStatusCode.NoContent)]
    [InlineData("/v1/admin/access/", HttpStatusCode.Forbidden, HttpStatusCode.NoContent)]
    [InlineData("/v1/admin//access", HttpStatusCode.Forbidden, HttpStatusCode.NotFound)]
    [InlineData("/v1//admin/access", HttpStatusCode.NotFound, HttpStatusCode.NotFound)]
    [InlineData("//v1/admin/access", HttpStatusCode.NotFound, HttpStatusCode.NotFound)]
    [InlineData("/v1%2Fadmin/access", HttpStatusCode.NotFound, HttpStatusCode.NotFound)]
    public async Task InvokeAsync_OtherSpellingOfPath_ReachesEndpointOnlyWithAdminAccess(
        string path,
        HttpStatusCode expectedWithoutAccess,
        HttpStatusCode expectedWithAccess
    )
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var token = TestTokens.Create(device.AuthUserId);

        var withoutAccess = await GetStatusCodeAsync(api, path, token);
        await SetAdminAccessAsync(device, hasAdminAccess: true);
        var withAccess = await GetStatusCodeAsync(api, path, token);

        Assert.Equal((expectedWithoutAccess, expectedWithAccess), (withoutAccess, withAccess));
    }

    [Fact]
    public async Task InvokeAsync_AdminAccessRevoked_RejectsNextRequestWithSameToken()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var token = TestTokens.Create(device.AuthUserId);
        await SetAdminAccessAsync(device, hasAdminAccess: true);
        Assert.Equal(HttpStatusCode.NoContent, await GetStatusCodeAsync(api, AccessPath, token));

        await SetAdminAccessAsync(device, hasAdminAccess: false);

        Assert.Equal(HttpStatusCode.Forbidden, await GetStatusCodeAsync(api, AccessPath, token));
    }

    [Fact]
    public async Task InvokeAsync_DeletionStarted_ReturnsForbidden()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await SetAdminAccessAsync(device, hasAdminAccess: true);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));

        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, AccessPath);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.AdminAccessMissing);
    }

    [Fact]
    public async Task InvokeAsync_WithoutAccount_ReturnsForbidden()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SyncTestDevice.WithoutAccount(api).SendAuthorizedAsync(HttpMethod.Get, AccessPath);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.AdminAccessMissing);
    }

    private static (HttpMethod Method, string Path)[] ReadAdminOperations(ApiHost api) =>
        [
            .. api
                .Services.GetRequiredService<EndpointDataSource>()
                .Endpoints.OfType<RouteEndpoint>()
                .Where(endpoint => new PathString(endpoint.RoutePattern.RawText).StartsWithSegments(AdminPath, StringComparison.OrdinalIgnoreCase))
                .SelectMany(endpoint =>
                    (endpoint.Metadata.GetMetadata<IHttpMethodMetadata>()?.HttpMethods ?? [HttpMethods.Get]).Select(method =>
                        (new HttpMethod(method), Regex.Replace(endpoint.RoutePattern.RawText!, @"\{[^}]+\}", Guid.NewGuid().ToString()))
                    )
                ),
        ];

    private static async Task<HttpStatusCode> GetStatusCodeAsync(ApiHost api, string path, string token)
    {
        // Uri would otherwise resolve encoded letters and dots itself before the request leaves the client
        var uri = new Uri(
            api.HttpClient.BaseAddress!.GetLeftPart(UriPartial.Authority) + path,
            new UriCreationOptions { DangerousDisablePathAndQueryCanonicalization = true }
        );
        using var request = new HttpRequestMessage(HttpMethod.Get, uri);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        using var response = await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
        return response.StatusCode;
    }

    private Task SetAdminAccessAsync(SyncTestDevice device, bool hasAdminAccess) =>
        new DatabaseAdministration(connectionString).SetAdminAccessAsync(device.AccountId, hasAdminAccess);
}
