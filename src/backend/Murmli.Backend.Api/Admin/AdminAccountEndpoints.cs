using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Credits;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Billing.Credits;

namespace Murmli.Backend.Api.Admin;

internal static class AdminAccountEndpoints
{
    private const int BookingsPerPage = 50;

    private const int MaximumAmount = 1_000_000;

    private const int MaximumReasonLength = 200;

    public static async Task<IResult> SearchAsync(
        [FromBody] AdminAccountSearchRequest? request,
        [FromServices] AdminAccountReader reader,
        CancellationToken cancellationToken
    )
    {
        if (request?.Term is not { } term)
        {
            return CommonProblems.InvalidRequest();
        }

        if (Guid.TryParse(term, out var accountId))
        {
            return TypedResults.Ok(
                new AdminAccountSearchResponse(
                    await reader.FindAsync(accountId, cancellationToken) is { } account ? [account] : [],
                    HasMore: false
                )
            );
        }

        return DisplayNames.TryNormalize(term, out var namePart, out _)
            ? TypedResults.Ok(await reader.SearchAsync(namePart, cancellationToken))
            : CommonProblems.InvalidRequest();
    }

    public static async Task<IResult> GetCreditsAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountRequest? request,
        [FromServices] AdminAccountReader reader,
        [FromServices] CreditLedger creditLedger,
        CancellationToken cancellationToken
    )
    {
        if (request?.AccountId is not { } accountId)
        {
            return CommonProblems.InvalidRequest();
        }

        if (await reader.FindAsync(accountId, cancellationToken) is not { } account)
        {
            return AccountMissing(accountId, GetOwnAccountId(httpContext));
        }

        var corrections = await creditLedger.GetCorrectionsAsync(accountId, cancellationToken);
        return TypedResults.Ok(
            new AdminAccountCreditsResponse(
                account,
                [
                    .. corrections.Select(correction => new AdminCreditCorrectionResponse(
                        correction.Amount,
                        correction.Reason,
                        correction.BookedAt.ToUnixTimeMilliseconds(),
                        correction.CorrectedBy
                    )),
                ]
            )
        );
    }

    public static async Task<IResult> ListCreditBookingsAsync(
        HttpContext httpContext,
        [FromBody] AdminCreditBookingsRequest? request,
        [FromServices] AdminAccountReader reader,
        [FromServices] CreditLedger creditLedger,
        CancellationToken cancellationToken
    )
    {
        CreditBookingPosition? before = null;
        if (
            request?.AccountId is not { } accountId
            || (request.Cursor is not null && !CreditBookingCursor.TryDecode(request.Cursor, out before))
        )
        {
            return CommonProblems.InvalidRequest();
        }

        // One more than the page shows whether another page follows
        var entries = await creditLedger.GetOwnBookingsAsync(accountId, before, BookingsPerPage + 1, cancellationToken);
        // Last, otherwise an account deleted in between looks as if it had no bookings
        if (await reader.FindAsync(accountId, cancellationToken) is not { } account)
        {
            return AccountMissing(accountId, GetOwnAccountId(httpContext));
        }

        return TypedResults.Ok(
            new AdminCreditBookingsResponse(
                account,
                [
                    .. entries
                        .Take(BookingsPerPage)
                        .Select(entry => new AdminCreditBookingResponse(
                            entry.Booking.Kind,
                            entry.Booking.Cause,
                            entry.Booking.ActionKind,
                            entry.Booking.Amount,
                            entry.Booking.BookedAt.ToUnixTimeMilliseconds(),
                            entry.IsOrderedByOther,
                            entry.CorrectionReason,
                            entry.CorrectedBy
                        )),
                ],
                entries.Count > BookingsPerPage ? CreditBookingCursor.Encode(entries[BookingsPerPage - 1].Booking) : null
            )
        );
    }

    public static async Task<IResult> CorrectCreditsAsync(
        HttpContext httpContext,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromBody] AdminCreditCorrectionRequest? request,
        [FromServices] AdminAccountReader reader,
        [FromServices] CreditLedger creditLedger,
        CancellationToken cancellationToken
    )
    {
        if (
            !SharingEndpoints.TryReadOperationId(operationIdHeader, out var operationId)
            || request is not { AccountId: { } accountId, Amount: { } amount and not 0 and >= -MaximumAmount and <= MaximumAmount }
            || FindReason(request.Reason) is not { } reason
        )
        {
            return CommonProblems.InvalidRequest();
        }

        var ownAccountId = GetOwnAccountId(httpContext);
        var result = await creditLedger.CorrectAsync(accountId, operationId, (int)amount, reason, ownAccountId, cancellationToken);
        return (result, await reader.FindAsync(accountId, cancellationToken)) switch
        {
            (CreditCorrectionResult.AccountGone, _) or (_, null) => AccountMissing(accountId, ownAccountId),
            (CreditCorrectionResult.Booked or CreditCorrectionResult.AlreadyBooked, { } account) => TypedResults.Ok(account),
            (CreditCorrectionResult.NotCovered, { Balance: var balance }) => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.CreditBalanceInsufficient,
                extensions: new Dictionary<string, object?> { ["balance"] = balance }
            ),
            (CreditCorrectionResult.RefundLocked, _) => Conflict(ProblemTypes.CreditBalanceLocked),
            _ => throw new UnreachableException(),
        };
    }

    public static Guid GetOwnAccountId(HttpContext httpContext) => httpContext.Features.GetRequiredFeature<AccountFeature>().AccountId;

    public static ProblemHttpResult AccountMissing(Guid accountId, Guid ownAccountId) =>
        accountId == ownAccountId ? CommonProblems.AccountGone() : AccountNotFound();

    public static IResult FoundOrMissing<TResponse>(TResponse? response, Guid accountId, Guid ownAccountId)
        where TResponse : class => response is null ? AccountMissing(accountId, ownAccountId) : TypedResults.Ok(response);

    public static ProblemHttpResult ChangeRefused(AdminAccountChangeResult result, string conflictType) =>
        result switch
        {
            AdminAccountChangeResult.OwnAccount => Conflict(ProblemTypes.OwnAccountNotAllowed),
            AdminAccountChangeResult.AuthorGone => CommonProblems.AccountGone(),
            AdminAccountChangeResult.AccountMissing => AccountNotFound(),
            AdminAccountChangeResult.Conflict => Conflict(conflictType),
            AdminAccountChangeResult.AccountHasAdminRole => Conflict(ProblemTypes.AccountHasAdminRole),
            AdminAccountChangeResult.AccountLocked => Conflict(ProblemTypes.AccountIsLocked),
            _ => throw new UnreachableException(),
        };

    // PostgreSQL text cannot store '\0'
    public static string? FindReason(string? reason) =>
        reason?.Trim() is { Length: > 0 and <= MaximumReasonLength } trimmed && !trimmed.Contains('\0') ? trimmed : null;

    private static ProblemHttpResult AccountNotFound() =>
        TypedResults.Problem(statusCode: StatusCodes.Status404NotFound, type: ProblemTypes.AccountNotFound);

    private static ProblemHttpResult Conflict(string type) => TypedResults.Problem(statusCode: StatusCodes.Status409Conflict, type: type);
}
