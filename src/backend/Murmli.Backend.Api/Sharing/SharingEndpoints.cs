using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Sync.Membership;

namespace Murmli.Backend.Api.Sharing;

internal static class SharingEndpoints
{
    public static async Task<IResult> CreateInvitationAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        [FromServices] InvitationLinks invitationLinks,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!rateLimiter.TryAcquireInvitation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        var (secretHash, link) = invitationLinks.Create();
        var creation = await membership.CreateInvitationAsync(account.AccountId, scopeId, secretHash, cancellationToken);
        return creation.Rejection is { } rejection
            ? SharingProblems.FromRejection(rejection)
            : TypedResults.Ok(new CreatedInvitationResponse(creation.InvitationId, link, creation.ExpiresAt.ToUnixTimeMilliseconds()));
    }

    public static async Task<IResult> ListInvitationsAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        var listing = await membership.ListInvitationsAsync(account.AccountId, scopeId, cancellationToken);
        return listing.Rejection is { } rejection
            ? SharingProblems.FromRejection(rejection)
            : TypedResults.Ok(
                new InvitationListResponse(
                    [
                        .. listing.Invitations.Select(invitation => new InvitationResponse(
                            invitation.InvitationId,
                            invitation.ExpiresAt.ToUnixTimeMilliseconds()
                        )),
                    ],
                    listing.ServerTime.ToUnixTimeMilliseconds()
                )
            );
    }

    public static async Task<IResult> RevokeInvitationAsync(
        HttpContext httpContext,
        Guid scopeId,
        Guid invitationId,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return await membership.RevokeInvitationAsync(account.AccountId, scopeId, invitationId, cancellationToken) is { } rejection
            ? SharingProblems.FromRejection(rejection)
            : TypedResults.NoContent();
    }

    private static ProblemHttpResult AccountGone() => TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);
}
