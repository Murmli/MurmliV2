using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Billing.Subscriptions;

namespace Murmli.Backend.Api.Subscriptions;

internal static class SubscriptionEndpoints
{
    public static async Task<IResult> ReportPurchaseAsync(
        HttpContext httpContext,
        [FromServices] PurchaseReportRateLimiter rateLimiter,
        [FromServices] SubscriptionRefresher refresher
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!rateLimiter.TryAcquire(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        try
        {
            // The app may close right after the purchase, its state must still arrive
            var result = await refresher.RefreshAsync(account.AccountId, CancellationToken.None);
            return result == SubscriptionRefreshResult.AccountGone
                ? AccountGone()
                : TypedResults.Ok(new PurchaseReportResponse(result == SubscriptionRefreshResult.Changed));
        }
        catch (RevenueCatUnavailableException)
        {
            return TypedResults.Problem(statusCode: StatusCodes.Status502BadGateway, type: ProblemTypes.StoreUnavailable);
        }
    }

    private static IResult AccountGone() => TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);
}
