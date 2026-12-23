using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Sync.Membership;

namespace Murmli.Backend.Api.Sharing;

internal static class SharingEndpoints
{
    public const string OperationIdHeader = "Murmli-Operation-Id";

    private const string InvitationLinkPath = "invite";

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

        var (secretHash, link) = invitationLinks.Create(InvitationLinkPath);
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

    public static async Task<IResult> PreviewInvitationAsync(
        HttpContext httpContext,
        [FromBody] InvitationSecretRequest? request,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!rateLimiter.TryAcquireInvitationUse(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.Secret is not { } secret)
        {
            return InvalidRequest();
        }

        if (!InvitationLinks.TryHash(secret, out var secretHash))
        {
            return SharingProblems.FromRejection(SyncMembershipRejection.InvitationNotFound);
        }

        var preview = await membership.PreviewInvitationAsync(account.AccountId, secretHash, cancellationToken);
        return preview.Rejection is { } rejection
            ? SharingProblems.FromRejection(rejection)
            : TypedResults.Ok(new InvitationPreviewResponse(preview.Kind, preview.Label, preview.OwnerName, preview.IsMember));
    }

    public static async Task<IResult> JoinAsync(
        HttpContext httpContext,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromBody] InvitationSecretRequest? request,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireInvitationUse(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.Secret is not { } secret)
        {
            return InvalidRequest();
        }

        if (!InvitationLinks.TryHash(secret, out var secretHash))
        {
            return SharingProblems.FromRejection(SyncMembershipRejection.InvitationNotFound);
        }

        var result = await membership.JoinAsync(account.AccountId, operationId, secretHash, cancellationToken);
        return result switch
        {
            { Reason: { } reason } => SharingProblems.FromRejection(reason),
            { ScopeId: { } scopeId } => TypedResults.Ok(new JoinResponse(scopeId)),
            _ => throw new UnreachableException(),
        };
    }

    public static async Task<IResult> RemoveMemberAsync(
        HttpContext httpContext,
        Guid scopeId,
        Guid memberId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return FromOperationResult(await membership.RemoveMemberAsync(account.AccountId, operationId, scopeId, memberId, cancellationToken));
    }

    public static async Task<IResult> LeaveAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return FromOperationResult(await membership.LeaveAsync(account.AccountId, operationId, scopeId, cancellationToken));
    }

    public static async Task<IResult> EndSharingAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return FromOperationResult(await membership.EndSharingAsync(account.AccountId, operationId, scopeId, cancellationToken));
    }

    public static async Task<IResult> OfferOwnershipAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromBody] OwnershipOfferRequest? request,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.MemberId is not { } memberId)
        {
            return InvalidRequest();
        }

        return FromOperationResult(
            await membership.OfferOwnershipAsync(account.AccountId, operationId, scopeId, memberId, cancellationToken)
        );
    }

    public static async Task<IResult> WithdrawOwnershipOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return FromOperationResult(await membership.WithdrawOwnershipOfferAsync(account.AccountId, operationId, scopeId, cancellationToken));
    }

    public static async Task<IResult> AcceptOwnershipOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return FromOperationResult(await membership.AcceptOwnershipOfferAsync(account.AccountId, operationId, scopeId, cancellationToken));
    }

    public static async Task<IResult> DeclineOwnershipOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return FromOperationResult(await membership.DeclineOwnershipOfferAsync(account.AccountId, operationId, scopeId, cancellationToken));
    }

    private static bool TryReadOperationId(string? operationIdHeader, out Guid operationId) =>
        Guid.TryParseExact(operationIdHeader, "D", out operationId) && operationId.Version == 4;

    private static IResult FromOperationResult(SyncMembershipResult result) =>
        result.Reason is { } reason ? SharingProblems.FromRejection(reason) : TypedResults.NoContent();

    private static ProblemHttpResult InvalidRequest() =>
        TypedResults.Problem(statusCode: StatusCodes.Status400BadRequest, type: ProblemTypes.InvalidRequest);

    private static ProblemHttpResult AccountGone() => TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);
}
