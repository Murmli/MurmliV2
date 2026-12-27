using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AiModelSteps
{
    public const string ActionKind = "refineShoppingListItem";

    private const string ModelsPath = "/v1/admin/ai/models";

    public static async Task<AiModelListResponse> ReadModelsAsync(this SyncTestDevice device)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, ModelsPath);
        return await AdminSettingSteps.ReadAsync<AiModelListResponse>(response);
    }

    public static Task<HttpResponseMessage> ChangeModelAsync(
        this SyncTestDevice device,
        string model,
        string? expectedModel,
        string actionKind = ActionKind
    ) => device.PutModelAsync(CreateChange(model, expectedModel), actionKind);

    public static async Task<HttpResponseMessage> PutModelAsync(
        this SyncTestDevice device,
        HttpContent? content,
        string actionKind = ActionKind
    )
    {
        using var request = new HttpRequestMessage(HttpMethod.Put, $"{ModelsPath}/{actionKind}") { Content = content };
        return await device.SendAuthorizedAsync(request);
    }

    public static HttpContent CreateChange(string model, string? expectedModel) =>
        JsonContent.Create(
            new
            {
                model = new { provider = "anthropic", model },
                expectedModel = expectedModel is null ? null : new { provider = "anthropic", model = expectedModel },
            }
        );
}
