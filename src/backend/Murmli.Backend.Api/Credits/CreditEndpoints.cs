using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Credits;

internal static class CreditEndpoints
{
    private const int BookingsPerPage = 50;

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

        var payerAccountId = await ledger.GetPayerAsync(account.AccountId, cancellationToken);
        var lots = await ledger.GetOpenLotsAsync(payerAccountId, cancellationToken);
        var quotaLot = lots.FirstOrDefault(lot => lot.Kind == CreditBookingKind.Quota);
        return TypedResults.Ok(
            new CreditsResponse(
                lots.Sum(lot => lot.Remaining),
                (payerAccountId == account.AccountId ? CreditOrigin.Own : CreditOrigin.Payer).Key,
                [
                    .. lots.Where(lot => lot.Remaining != 0)
                        .Select(lot => new CreditLotResponse(lot.Remaining, lot.ExpiresAt?.ToUnixTimeMilliseconds())),
                ],
                quotaLot is null ? null : new CreditPeriodResponse(quotaLot.Amount, quotaLot.ExpiresAt!.Value.ToUnixTimeMilliseconds()),
                prices
            )
        );
    }

    public static async Task<IResult> ListBookingsAsync(
        HttpContext httpContext,
        string? cursor,
        [FromServices] CreditLedger ledger,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        CreditBookingPosition? before = null;
        if (cursor is not null && !CreditBookingCursor.TryDecode(cursor, out before))
        {
            return TypedResults.Problem(statusCode: StatusCodes.Status400BadRequest, type: ProblemTypes.InvalidRequest);
        }

        // One more than the page shows whether another page follows
        var bookings = await ledger.GetBookingsAsync(account.AccountId, before, BookingsPerPage + 1, cancellationToken);
        return TypedResults.Ok(
            new CreditBookingListResponse(
                [
                    .. bookings
                        .Take(BookingsPerPage)
                        .Select(booking => new CreditBookingResponse(
                            booking.Kind,
                            booking.Cause,
                            booking.ActionKind,
                            booking.Amount,
                            booking.BookedAt.ToUnixTimeMilliseconds()
                        )),
                ],
                bookings.Count > BookingsPerPage ? CreditBookingCursor.Encode(bookings[BookingsPerPage - 1]) : null
            )
        );
    }

    private static ProblemHttpResult AccountGone() =>
        TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);
}
