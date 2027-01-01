using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Apps;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AppVersionSteps
{
    public const string QueryPath = "/app-version";

    public const string MinimumsPath = "/v1/admin/app/minimum-versions";

    public static async Task<HttpResponseMessage> SendFromAppAsync(
        this ApiHost api,
        HttpMethod method,
        string path,
        string? version,
        string? platform = "ios",
        string? token = null
    )
    {
        using var request = new HttpRequestMessage(method, path);
        AddRelease(request.Headers, platform, version);
        if (token is not null)
        {
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        }

        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }

    public static void AddRelease(HttpRequestHeaders headers, string? platform, string? version)
    {
        if (platform is not null)
        {
            headers.TryAddWithoutValidation("Murmli-App-Platform", platform);
        }

        if (version is not null)
        {
            headers.TryAddWithoutValidation("Murmli-App-Version", version);
        }
    }

    public static async Task<bool> IsSupportedAsync(this ApiHost api, string version, string platform = "ios") =>
        (await api.SendFromAppAsync(HttpMethod.Get, QueryPath, version, platform).ReadBodyAsync<AppVersionResponse>()).IsSupported;

    public static Task<HttpResponseMessage> ChangeMinimumVersionAsync(
        this SyncTestDevice device,
        string? minimumVersion,
        string? expectedMinimumVersion,
        string platform = "ios",
        string reason = "made-up reason"
    ) =>
        device.PutMinimumVersionAsync(
            platform,
            JsonContent.Create(
                new
                {
                    minimumVersion,
                    expectedMinimumVersion,
                    reason,
                }
            )
        );

    public static Task<HttpResponseMessage> PutMinimumVersionAsync(this SyncTestDevice device, string platform, string? body) =>
        device.PutMinimumVersionAsync(platform, body is null ? null : new StringContent(body, Encoding.UTF8, "application/json"));

    public static Task<MinimumAppVersionListResponse> ReadMinimumVersionsAsync(this SyncTestDevice device) =>
        device.SendAuthorizedAsync(HttpMethod.Get, MinimumsPath).ReadBodyAsync<MinimumAppVersionListResponse>();

    // Moves the clock on until every instance reads the minimum versions again
    public static void ForgetMinimumVersions(this ApiHost api) => api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

    private static async Task<HttpResponseMessage> PutMinimumVersionAsync(this SyncTestDevice device, string platform, HttpContent? content)
    {
        using var request = new HttpRequestMessage(HttpMethod.Put, $"{MinimumsPath}/{platform}") { Content = content };
        return await device.SendAuthorizedAsync(request);
    }
}
