using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Billing.Subscriptions;

namespace Murmli.Backend.Api.Admin;

internal static class AdminAccountSubscriptionEndpoints
{
    public static async Task<IResult> GetSubscriptionsAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountRequest? request,
        [FromServices] AdminAccountReader reader,
        [FromServices] AccountAccessReader accessReader,
        CancellationToken cancellationToken
    )
    {
        if (request?.AccountId is not { } accountId)
        {
            return CommonProblems.InvalidRequest();
        }

        var subscriptions = await ReadSubscriptionsAsync(accessReader, accountId, cancellationToken);
        // Last, otherwise an account deleted in between looks as if it had never had a subscription
        return await reader.FindAsync(accountId, cancellationToken) is { } account
            ? TypedResults.Ok(new AdminAccountSubscriptionsResponse(account, subscriptions))
            : AdminAccountEndpoints.AccountMissing(accountId, AdminAccountEndpoints.GetOwnAccountId(httpContext));
    }

    public static async Task<IResult> RefreshSubscriptionsAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountRequest? request,
        [FromServices] SubscriptionRefresher refresher,
        [FromServices] AdminAccountReader reader,
        [FromServices] AccountAccessReader accessReader,
        CancellationToken cancellationToken
    )
    {
        if (request?.AccountId is not { } accountId)
        {
            return CommonProblems.InvalidRequest();
        }

        SubscriptionRefreshResult result;
        try
        {
            // Whoever asked may close the page, what RevenueCat answers must still be stored
            result = await refresher.RefreshAsync(accountId, CancellationToken.None);
        }
        catch (RevenueCatUnavailableException)
        {
            return TypedResults.Problem(statusCode: StatusCodes.Status502BadGateway, type: ProblemTypes.StoreUnavailable);
        }

        var subscriptions = await ReadSubscriptionsAsync(accessReader, accountId, cancellationToken);
        return result != SubscriptionRefreshResult.AccountGone && await reader.FindAsync(accountId, cancellationToken) is { } account
            ? TypedResults.Ok(new AdminSubscriptionRefreshResponse(result == SubscriptionRefreshResult.Changed, account, subscriptions))
            : AdminAccountEndpoints.AccountMissing(accountId, AdminAccountEndpoints.GetOwnAccountId(httpContext));
    }

    private static async Task<IReadOnlyList<AdminSubscriptionResponse>> ReadSubscriptionsAsync(
        AccountAccessReader accessReader,
        Guid accountId,
        CancellationToken cancellationToken
    ) =>
        [
            .. (await accessReader.GetSubscriptionsAsync(accountId, cancellationToken)).Select(entry => new AdminSubscriptionResponse(
                entry.Subscription.ProductId,
                entry.Subscription.Status,
                entry.Subscription.PeriodStartsAt.ToUnixTimeMilliseconds(),
                entry.Subscription.PeriodEndsAt?.ToUnixTimeMilliseconds(),
                entry.Subscription.PaidPeriodStartsAt?.ToUnixTimeMilliseconds(),
                entry.Subscription.PaidPeriodEndsAt?.ToUnixTimeMilliseconds(),
                entry.Subscription.RefundedPeriodStartsAt?.ToUnixTimeMilliseconds(),
                entry.IsActive,
                entry.Subscription.AutoRenewalStatus,
                entry.Subscription.Status is not null,
                entry.Subscription.Environment == "sandbox",
                entry.Subscription.FetchedAt.ToUnixTimeMilliseconds()
            )),
        ];
}
