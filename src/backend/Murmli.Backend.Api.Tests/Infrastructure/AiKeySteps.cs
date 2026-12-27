using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AiKeySteps
{
    private const string KeysPath = "/v1/admin/ai/keys";

    public static async Task<AiKeyListResponse> ReadKeysAsync(this SyncTestDevice device)
    {
        using var response = await device.SendKeyAsync(HttpMethod.Get, content: null);
        return await AdminSettingSteps.ReadAsync<AiKeyListResponse>(response);
    }

    public static async Task<Guid[]> ReadKeyIdsAsync(this SyncTestDevice device) =>
        [.. (await device.ReadKeysAsync()).Keys.Select(key => key.Id)];

    public static Task<HttpResponseMessage> PostKeyAsync(this SyncTestDevice device, string name, string key, Guid[] expectedKeyIds) =>
        device.SendKeyAsync(
            HttpMethod.Post,
            JsonContent.Create(
                new
                {
                    provider = "anthropic",
                    name,
                    key,
                    expectedKeyIds,
                }
            )
        );

    public static Task<HttpResponseMessage> MoveKeyAsync(this SyncTestDevice device, Guid keyId, int position, Guid[] expectedKeyIds) =>
        device.SendKeyAsync(HttpMethod.Put, JsonContent.Create(new { position, expectedKeyIds }), $"/{keyId}/position");

    public static Task<HttpResponseMessage> RemoveKeyAsync(this SyncTestDevice device, Guid keyId, Guid[] expectedKeyIds) =>
        device.SendKeyAsync(HttpMethod.Delete, JsonContent.Create(new { expectedKeyIds }), $"/{keyId}");

    public static async Task<HttpResponseMessage> SendKeyAsync(
        this SyncTestDevice device,
        HttpMethod method,
        HttpContent? content,
        string pathSuffix = ""
    )
    {
        using var request = new HttpRequestMessage(method, KeysPath + pathSuffix) { Content = content };
        return await device.SendAuthorizedAsync(request);
    }
}
