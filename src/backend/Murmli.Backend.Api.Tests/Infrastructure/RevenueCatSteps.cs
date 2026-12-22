using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json.Nodes;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Billing.Subscriptions;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class RevenueCatSteps
{
    public const string AnonymousId = "$RCAnonymousID:0123456789abcdef";

    // The clock of ApiHost starts here, the tests count in days from it
    public static readonly DateTimeOffset Start = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);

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

    public static async Task<bool> RefreshAsync(ApiHost api, string authUserId)
    {
        var report = await ReportPurchaseAsync(api, authUserId);
        Assert.Equal(HttpStatusCode.OK, report.StatusCode);
        return Assert.NotNull(report.SubscriptionChanged);
    }

    public static async Task<bool> IsActiveAsync(ApiHost api, Guid accountId)
    {
        await using var scope = api.Services.CreateAsyncScope();
        return await scope.ServiceProvider.GetRequiredService<SubscriptionReader>().HasActiveSubscriptionAsync(accountId, CancellationToken);
    }

    public static Task<bool> IsLockedAsync(ApiHost api, Guid accountId) =>
        api.QueryDatabaseAsync(context =>
            context.Set<CreditBalance>().AnyAsync(balance => balance.AccountId == accountId && balance.IsRefundLocked, CancellationToken)
        );

    public static Task<List<Subscription>> ReadSubscriptionsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context.Set<Subscription>().AsNoTracking().OrderBy(subscription => subscription.Id).ToListAsync(CancellationToken)
        );

    internal sealed record PurchaseReport(HttpStatusCode StatusCode, bool? SubscriptionChanged, string? ProblemType, bool HasRetryAfter);
}
