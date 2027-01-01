using System.Net;
using System.Net.Http.Json;
using System.Text;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminAccountSteps
{
    public const string SearchPath = "/v1/admin/accounts/search";

    public const string CreditsPath = "/v1/admin/accounts/credits";

    public const string BookingsPath = "/v1/admin/accounts/credit-bookings";

    public const string CorrectionsPath = "/v1/admin/accounts/credit-corrections";

    public const string AiUsagePath = "/v1/admin/accounts/ai-usage";

    public const string SubscriptionsPath = "/v1/admin/accounts/subscriptions";

    public const string SubscriptionRefreshesPath = "/v1/admin/accounts/subscription-refreshes";

    public static async Task<SyncTestDevice> SignInAsync(ApiHost api, string displayName)
    {
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await device.SetDisplayNameAsync(displayName).SucceedAsync();
        return device;
    }

    public static async Task<Guid> EndAccountAsync(ApiHost api, SyncTestDevice device, string state)
    {
        if (state == "unknown")
        {
            return Guid.NewGuid();
        }

        var isDeleted = state == "deleted";
        api.AuthService.ResponseStatusCode = isDeleted ? HttpStatusCode.NoContent : HttpStatusCode.ServiceUnavailable;
        Assert.Equal(isDeleted ? HttpStatusCode.NoContent : HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));
        return device.AccountId;
    }

    public static Task<HttpResponseMessage> SearchAccountsAsync(this SyncTestDevice device, string? term) =>
        device.PostAsync(SearchPath, JsonContent.Create(new { term }));

    public static Task<AdminAccountSearchResponse> FindAccountsAsync(this SyncTestDevice device, string term) =>
        device.SearchAccountsAsync(term).ReadBodyAsync<AdminAccountSearchResponse>();

    public static Task<HttpResponseMessage> GetAccountCreditsAsync(this SyncTestDevice device, Guid accountId) =>
        device.PostAsync(CreditsPath, JsonContent.Create(new { accountId }));

    public static Task<AdminAccountCreditsResponse> ReadAccountCreditsAsync(this SyncTestDevice device, Guid accountId) =>
        device.GetAccountCreditsAsync(accountId).ReadBodyAsync<AdminAccountCreditsResponse>();

    public static Task<HttpResponseMessage> GetAccountBookingsAsync(this SyncTestDevice device, Guid accountId, string? cursor = null) =>
        device.PostAsync(BookingsPath, JsonContent.Create(new { accountId, cursor }));

    public static Task<AdminCreditBookingsResponse> ReadAccountBookingsAsync(this SyncTestDevice device, Guid accountId, string? cursor = null) =>
        device.GetAccountBookingsAsync(accountId, cursor).ReadBodyAsync<AdminCreditBookingsResponse>();

    public static Task<HttpResponseMessage> CorrectCreditsAsync(
        this SyncTestDevice device,
        Guid accountId,
        long amount,
        string reason = "made-up reason",
        Guid? operationId = null
    ) =>
        device.PostAsync(
            CorrectionsPath,
            JsonContent.Create(
                new
                {
                    accountId,
                    amount,
                    reason,
                }
            ),
            (operationId ?? Guid.NewGuid()).ToString()
        );

    public static Task<HttpResponseMessage> GetAccountAiUsageAsync(
        this SyncTestDevice device,
        Guid accountId,
        DateOnly? from = null,
        DateOnly? to = null
    ) =>
        device.PostAsync(
            AiUsagePath,
            JsonContent.Create(
                new
                {
                    accountId,
                    from,
                    to,
                }
            )
        );

    public static Task<AdminAccountAiUsageResponse> ReadAccountAiUsageAsync(
        this SyncTestDevice device,
        Guid accountId,
        DateOnly? from = null,
        DateOnly? to = null
    ) => device.GetAccountAiUsageAsync(accountId, from, to).ReadBodyAsync<AdminAccountAiUsageResponse>();

    public static Task<HttpResponseMessage> GetAccountSubscriptionsAsync(this SyncTestDevice device, Guid accountId) =>
        device.PostAsync(SubscriptionsPath, JsonContent.Create(new { accountId }));

    public static Task<AdminAccountSubscriptionsResponse> ReadAccountSubscriptionsAsync(this SyncTestDevice device, Guid accountId) =>
        device.GetAccountSubscriptionsAsync(accountId).ReadBodyAsync<AdminAccountSubscriptionsResponse>();

    public static Task<HttpResponseMessage> RefreshAccountSubscriptionsAsync(this SyncTestDevice device, Guid accountId) =>
        device.PostAsync(SubscriptionRefreshesPath, JsonContent.Create(new { accountId }));

    public static Task<AdminSubscriptionRefreshResponse> ReadRefreshedSubscriptionsAsync(this SyncTestDevice device, Guid accountId) =>
        device.RefreshAccountSubscriptionsAsync(accountId).ReadBodyAsync<AdminSubscriptionRefreshResponse>();

    public static Task<HttpResponseMessage> PostJsonAsync(
        this SyncTestDevice device,
        string path,
        string? body,
        string? operationIdHeader = null
    ) => device.PostAsync(path, body is null ? null : new StringContent(body, Encoding.UTF8, "application/json"), operationIdHeader);

    public static async Task<HttpResponseMessage> PostAsync(
        this SyncTestDevice device,
        string path,
        HttpContent? content,
        string? operationIdHeader = null
    )
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, path) { Content = content };
        if (operationIdHeader is not null)
        {
            request.Headers.TryAddWithoutValidation(SharingRequests.OperationIdHeader, operationIdHeader);
        }

        return await device.SendAuthorizedAsync(request);
    }
}
