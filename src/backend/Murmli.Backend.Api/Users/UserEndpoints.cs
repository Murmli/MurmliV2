using System.Diagnostics;
using System.Security.Claims;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Sync.Accounts;

namespace Murmli.Backend.Api.Users;

internal static class UserEndpoints
{
    public static async Task<Results<Ok<UserResponse>, UnauthorizedHttpResult>> GetMeAsync(
        ClaimsPrincipal user,
        UserRegistry userRegistry,
        CancellationToken cancellationToken
    )
    {
        var authUserId = user.GetAuthUserId();
        var account = await userRegistry.GetOrCreateAsync(authUserId, user.GetIssuedAt(), cancellationToken);
        if (account is null)
        {
            return TypedResults.Unauthorized();
        }

        if (account.DeletionStartedAt is not null)
        {
            // Signing in finishes a deletion that stopped after the marker, like a repeated DELETE
            await userRegistry.CompleteDeletionAsync(authUserId, CancellationToken.None);
            return TypedResults.Unauthorized();
        }

        // Null only for a row an older revision inserted after the lookup of this request
        return TypedResults.Ok(new UserResponse(account.Id, account.DisplayName ?? "", account.DisplayNameConfirmedAt is not null));
    }

    public static async Task<IResult> SetDisplayNameAsync(
        HttpContext httpContext,
        [FromBody] DisplayNameRequest? request,
        [FromServices] SyncAccountLifecycle syncAccountLifecycle
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (request?.DisplayName is null)
        {
            return TypedResults.Problem(statusCode: StatusCodes.Status400BadRequest, type: ProblemTypes.InvalidRequest);
        }

        if (!DisplayNames.TryNormalize(request.DisplayName, out var displayName, out var reason))
        {
            return TypedResults.Problem(
                statusCode: StatusCodes.Status400BadRequest,
                type: ProblemTypes.DisplayNameInvalid,
                extensions: new Dictionary<string, object?> { ["reason"] = reason }
            );
        }

        // The app may close right after the tap, a started rename must still reach every member entry
        var change = await syncAccountLifecycle.ChangeDisplayNameAsync(account.AccountId, displayName, CancellationToken.None);
        return change switch
        {
            { Status: SyncDisplayNameChangeStatus.Changed or SyncDisplayNameChangeStatus.Confirmed } => TypedResults.Ok(
                new UserResponse(account.AccountId, displayName, DisplayNameConfirmed: true)
            ),
            { Status: SyncDisplayNameChangeStatus.LimitReached, NextChangeAt: { } nextChangeAt } => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.DisplayNameChangeLimitReached,
                extensions: new Dictionary<string, object?> { ["nextChangeAt"] = nextChangeAt.ToUnixTimeMilliseconds() }
            ),
            { Status: SyncDisplayNameChangeStatus.AccountGone } => AccountGone(),
            _ => throw new UnreachableException(),
        };
    }

    public static async Task<Results<NoContent, ProblemHttpResult>> DeleteMeAsync(ClaimsPrincipal user, UserRegistry userRegistry)
    {
        // The app may close right after the tap, a started deletion must still run to the end
        if (await userRegistry.DeleteAsync(user.GetAuthUserId(), CancellationToken.None))
        {
            return TypedResults.NoContent();
        }

        return TypedResults.Problem(statusCode: StatusCodes.Status502BadGateway);
    }

    private static ProblemHttpResult AccountGone() => TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);
}
