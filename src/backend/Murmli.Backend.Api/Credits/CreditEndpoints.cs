using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Settings;

namespace Murmli.Backend.Api.Credits;

internal static class CreditEndpoints
{
    private const string OwnBalance = "own";

    public static async Task<IResult> GetCreditsAsync(
        HttpContext httpContext,
        [FromServices] CreditLedger ledger,
        [FromServices] BillingSettingsReader settings,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        var prices = new List<ActionPriceResponse>();
        foreach (var (actionKind, setting) in BillingSettings.ActionPrices)
        {
            prices.Add(new ActionPriceResponse(actionKind.Key, await settings.GetAsync(setting, cancellationToken)));
        }

        var lots = await ledger.GetOpenLotsAsync(account.AccountId, cancellationToken);
        return TypedResults.Ok(
            new CreditsResponse(
                lots.Sum(lot => lot.Remaining),
                OwnBalance,
                [
                    .. lots.Where(lot => lot.Remaining != 0)
                        .Select(lot => new CreditLotResponse(lot.Remaining, lot.ExpiresAt?.ToUnixTimeMilliseconds())),
                ],
                prices
            )
        );
    }

    private static ProblemHttpResult AccountGone() =>
        TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);
}
