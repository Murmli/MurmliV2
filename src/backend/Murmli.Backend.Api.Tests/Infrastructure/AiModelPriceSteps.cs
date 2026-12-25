using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AiModelPriceSteps
{
    private const string PricesPath = "/v1/admin/ai/prices";

    public static async Task<AiModelPriceListResponse> ReadPricesAsync(this SyncTestDevice device)
    {
        using var response = await device.SendAuthorizedAsync(HttpMethod.Get, PricesPath);
        return await AdminSettingSteps.ReadAsync<AiModelPriceListResponse>(response);
    }

    public static async Task<AiModelPriceResponse> AddPriceAsync(this SyncTestDevice device, string model, AiModelPriceState state)
    {
        using var response = await device.PostPriceAsync(model, state);
        return await AdminSettingSteps.ReadAsync<AiModelPriceResponse>(response);
    }

    public static Task<HttpResponseMessage> PostPriceAsync(this SyncTestDevice device, string model, AiModelPriceState state) =>
        device.SendPriceAsync(HttpMethod.Post, priceId: null, JsonContent.Create(new { model, state }));

    public static Task<HttpResponseMessage> PutPriceAsync(
        this SyncTestDevice device,
        Guid priceId,
        AiModelPriceState state,
        AiModelPriceState expectedState
    ) => device.SendPriceAsync(HttpMethod.Put, priceId, JsonContent.Create(new { state, expectedState }));

    public static Task<HttpResponseMessage> DeletePriceAsync(this SyncTestDevice device, Guid priceId, AiModelPriceState expectedState) =>
        device.SendPriceAsync(HttpMethod.Delete, priceId, JsonContent.Create(new { expectedState }));

    public static async Task<HttpResponseMessage> SendPriceAsync(
        this SyncTestDevice device,
        HttpMethod method,
        Guid? priceId,
        HttpContent? content
    )
    {
        using var request = new HttpRequestMessage(method, priceId is null ? PricesPath : $"{PricesPath}/{priceId}") { Content = content };
        return await device.SendAuthorizedAsync(request);
    }
}
