using System.Net;
using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminSettingSteps
{
    public const string SettingsPath = "/v1/admin/settings";

    public static async Task<SyncTestDevice> SignInAdminAsync(ApiHost api, string connectionString)
    {
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await new DatabaseAdministration(connectionString).SetAdminAccessAsync(device.AccountId, hasAdminAccess: true);
        return device;
    }

    public static Task<ApiHost> StartApiAsync(string connectionString, LostCommitAnswer? commits = null, string? lockTimeout = null)
    {
        var configuration = new Dictionary<string, string?> { ["Database:MaxRetryDelay"] = "00:00:00.010" };
        if (lockTimeout is not null)
        {
            configuration["Sync:LockTimeout"] = lockTimeout;
        }

        return ApiHost.StartAsync(connectionString, configuration, interceptor: commits);
    }

    public static string GetChangesPath(string name) => $"{SettingsPath}/{name}/changes";

    public static async Task<AdminSettingListResponse> ReadSettingsAsync(this SyncTestDevice device)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, SettingsPath);
        return await ReadAsync<AdminSettingListResponse>(response);
    }

    public static async Task<IReadOnlyList<AdminSettingChangeResponse>> ReadSettingChangesAsync(this SyncTestDevice device, string name)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, GetChangesPath(name));
        return (await ReadAsync<AdminSettingChangeListResponse>(response)).Changes;
    }

    public static Task<HttpResponseMessage> ChangeSettingAsync(this SyncTestDevice device, string name, string value, string? expectedValue) =>
        device.PutSettingAsync(name, JsonContent.Create(new AdminSettingChangeRequest(value, expectedValue)));

    public static async Task<HttpResponseMessage> PutSettingAsync(this SyncTestDevice device, string name, HttpContent? content)
    {
        using var request = new HttpRequestMessage(HttpMethod.Put, $"{SettingsPath}/{name}") { Content = content };
        return await device.SendAuthorizedAsync(request);
    }

    public static async Task<T> ReadAsync<T>(HttpResponseMessage response)
    {
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return Assert.IsType<T>(await response.Content.ReadFromJsonAsync<T>(TestContext.Current.CancellationToken));
    }
}
