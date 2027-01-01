using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class RevenueCatSteps
{
    public const string AnonymousId = "$RCAnonymousID:0123456789abcdef";

    // The tests count in days from here
    public static readonly DateTimeOffset Start = ApiHost.ClockStart;

    public static readonly TimeSpan RenewalTolerance = TimeSpan.FromMinutes(90);

    private static CancellationToken CancellationToken => TestContext.Current.CancellationToken;

    public static JsonObject CreateSubscription(
        string id,
        double startDay,
        double? endDay,
        string status = "active",
        bool givesAccess = true,
        bool isPaymentPending = false
    ) =>
        new()
        {
            ["object"] = "subscription",
            ["id"] = id,
            ["product_id"] = "prodtest",
            ["starts_at"] = 1,
            ["current_period_starts_at"] = Start.AddDays(startDay).ToUnixTimeMilliseconds(),
            ["current_period_ends_at"] = endDay is { } end ? Start.AddDays(end).ToUnixTimeMilliseconds() : null,
            ["gives_access"] = givesAccess,
            ["pending_payment"] = isPaymentPending,
            ["auto_renewal_status"] = "will_renew",
            ["status"] = status,
            ["total_revenue_in_usd"] = new JsonObject { ["gross"] = 98765.4321 },
            ["environment"] = "sandbox",
            ["store"] = "test_store",
            ["store_subscription_identifier"] = 12345678,
            ["management_url"] = null,
            ["field_added_later"] = new JsonArray(1, "x"),
        };

    public static JsonObject CreateExpiredSubscription(string id, double startDay, double endDay) =>
        CreateSubscription(id, startDay, endDay, "expired", givesAccess: false);

    public static byte[] CreateEvent(string id, string type, params (string Field, JsonNode? Value)[] fields)
    {
        var content = new JsonObject
        {
            ["id"] = id,
            ["type"] = type,
            ["price"] = 123.45,
            ["field_added_later"] = new JsonObject { ["nested"] = new JsonArray(1) },
        };
        foreach (var (field, value) in fields)
        {
            content[field] = value;
        }

        return Encoding.UTF8.GetBytes(new JsonObject { ["api_version"] = "1.0", ["event"] = content }.ToJsonString());
    }

    public static string Sign(byte[] body, string secret = ApiHost.WebhookSigningSecret)
    {
        byte[] signedContent = [.. "1767225600."u8, .. body];
        return $"t=1767225600,v1={Convert.ToHexStringLower(HMACSHA256.HashData(Encoding.UTF8.GetBytes(secret), signedContent))}";
    }

    public static Task<HttpStatusCode> SendEventAsync(ApiHost api, byte[] body) =>
        SendEventAsync(api, body, ApiHost.WebhookAuthorization, Sign(body));

    public static async Task<HttpStatusCode> SendEventAsync(ApiHost api, byte[] body, string? authorization, string? signature)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/revenuecat/events") { Content = new ByteArrayContent(body) };
        request.Content.Headers.ContentType = new MediaTypeHeaderValue("application/json");
        if (authorization is not null)
        {
            request.Headers.TryAddWithoutValidation("Authorization", authorization);
        }

        if (signature is not null)
        {
            request.Headers.Add("X-RevenueCat-Webhook-Signature", signature);
        }

        using var response = await api.HttpClient.SendAsync(request, CancellationToken);
        return response.StatusCode;
    }

    public static async Task<PurchaseReport> ReportPurchaseAsync(ApiHost api, string authUserId)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/users/me/purchases");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(authUserId));
        using var response = await api.HttpClient.SendAsync(request, CancellationToken);
        var body = await response.Content.ReadFromJsonAsync<JsonObject>(CancellationToken);
        return new PurchaseReport(
            response.StatusCode,
            body?["subscriptionChanged"]?.GetValue<bool>(),
            body?["type"]?.GetValue<string>(),
            response.Headers.RetryAfter is not null
        );
    }

    // Answers only once the server knows that the client is gone. The host needs AddHttpContextAccessor
    public static void LoseClientDuringTheQuery(ApiHost api) =>
        api.RevenueCat.BeforeAnswer = _ =>
        {
            var aborted = new TaskCompletionSource();
            api.Services.GetRequiredService<IHttpContextAccessor>().HttpContext!.RequestAborted.Register(aborted.SetResult);
            api.HttpClient.CancelPendingRequests();
            return aborted.Task;
        };

    public static async Task<bool> RefreshAsync(ApiHost api, string authUserId)
    {
        var report = await ReportPurchaseAsync(api, authUserId);
        Assert.Equal(HttpStatusCode.OK, report.StatusCode);
        return Assert.NotNull(report.SubscriptionChanged);
    }

    public static async Task<Guid> SubscribeAsync(ApiHost api, string authUserId)
    {
        var accountId = await api.GetMeAsync(authUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, authUserId);
        return accountId;
    }

    public static async Task<Guid> UseCreditsOfSubscriptionAsync(ApiHost api, string authUserId)
    {
        var accountId = await SubscribeAsync(api, authUserId);
        await CreditSteps.DebitAsync(api, accountId, "order", 8);
        api.TimeProvider.SetUtcNow(Start.AddDays(10));
        return accountId;
    }

    public static async Task<Guid> RefundWithUsedCreditsAsync(ApiHost api, string authUserId)
    {
        var accountId = await UseCreditsOfSubscriptionAsync(api, authUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));
        await RefreshAsync(api, authUserId);
        Assert.True(await IsLockedAsync(api, accountId));
        return accountId;
    }

    public static Task RunAsync(ApiHost api) => api.Services.GetRequiredService<RevenueCatRunner>().RunAsync(CancellationToken);

    public static async Task<string> ReadAccessReasonAsync(ApiHost api, Guid accountId)
    {
        await using var scope = api.Services.CreateAsyncScope();
        return (await scope.ServiceProvider.GetRequiredService<AccountAccessReader>().ReadAsync(accountId, CancellationToken)).Reason;
    }

    public static async Task<bool> IsActiveAsync(ApiHost api, Guid accountId) =>
        await ReadAccessReasonAsync(api, accountId) == AccountAccessReason.Subscription;

    public static Task<bool> IsLockedAsync(ApiHost api, Guid accountId) =>
        api.QueryDatabaseAsync(context =>
            context.Set<CreditBalance>().AnyAsync(balance => balance.AccountId == accountId && balance.IsRefundLocked, CancellationToken)
        );

    public static Task<List<Subscription>> ReadSubscriptionsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context.Set<Subscription>().AsNoTracking().OrderBy(subscription => subscription.Id).ToListAsync(CancellationToken)
        );

    public static Task<List<RevenueCatEvent>> ReadEventsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context.Set<RevenueCatEvent>().AsNoTracking().OrderBy(storedEvent => storedEvent.ReceivedAt).ToListAsync(CancellationToken)
        );

    public static Task<List<RevenueCatDeletion>> ReadDeletionsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Set<RevenueCatDeletion>().AsNoTracking().ToListAsync(CancellationToken));

    internal sealed record PurchaseReport(HttpStatusCode StatusCode, bool? SubscriptionChanged, string? ProblemType, bool HasRetryAfter);
}
