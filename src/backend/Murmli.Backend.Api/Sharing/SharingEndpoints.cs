using Microsoft.AspNetCore.Http;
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
            return CommonProblems.AccountGone();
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
            return CommonProblems.AccountGone();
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
            return CommonProblems.AccountGone();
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
            return CommonProblems.AccountGone();
        }

        if (!rateLimiter.TryAcquireInvitationUse(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.Secret is not { } secret)
        {
            return CommonProblems.InvalidRequest();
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
            return CommonProblems.AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return CommonProblems.InvalidRequest();
        }

        if (!rateLimiter.TryAcquireInvitationUse(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.Secret is not { } secret)
        {
            return CommonProblems.InvalidRequest();
        }

        if (!InvitationLinks.TryHash(secret, out var secretHash))
        {
            return SharingProblems.FromRejection(SyncMembershipRejection.InvitationNotFound);
        }

        var (rejection, scopeId) = await membership.JoinAsync(account.AccountId, operationId, secretHash, cancellationToken);
        return rejection is null ? TypedResults.Ok(new JoinResponse(scopeId)) : SharingProblems.FromRejection(rejection);
    }

    public static Task<IResult> RemoveMemberAsync(
        HttpContext httpContext,
        Guid scopeId,
        Guid memberId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                FromOperationResult(await membership.RemoveMemberAsync(accountId, operationId, scopeId, memberId, cancellationToken))
        );

    public static Task<IResult> LeaveAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                FromOperationResult(await membership.LeaveAsync(accountId, operationId, scopeId, cancellationToken))
        );

    public static Task<IResult> EndSharingAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                FromOperationResult(await membership.EndSharingAsync(accountId, operationId, scopeId, cancellationToken))
        );

    public static Task<IResult> OfferOwnershipAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromBody] OwnershipOfferRequest? request,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                request?.MemberId is { } memberId
                    ? FromOperationResult(await membership.OfferOwnershipAsync(accountId, operationId, scopeId, memberId, cancellationToken))
                    : CommonProblems.InvalidRequest()
        );

    public static Task<IResult> WithdrawOwnershipOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                FromOperationResult(await membership.WithdrawOwnershipOfferAsync(accountId, operationId, scopeId, cancellationToken))
        );

    public static Task<IResult> AcceptOwnershipOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                FromOperationResult(await membership.AcceptOwnershipOfferAsync(accountId, operationId, scopeId, cancellationToken))
        );

    public static Task<IResult> DeclineOwnershipOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = OperationIdHeader)] string? operationIdHeader,
        [FromServices] SyncMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            async (accountId, operationId) =>
                FromOperationResult(await membership.DeclineOwnershipOfferAsync(accountId, operationId, scopeId, cancellationToken))
        );

    public static async Task<IResult> RunOperationAsync(
        HttpContext httpContext,
        string? operationIdHeader,
        SharingRateLimiter rateLimiter,
        Func<Guid, Guid, Task<IResult>> runAsync
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return CommonProblems.AccountGone();
        }

        if (!TryReadOperationId(operationIdHeader, out var operationId))
        {
            return CommonProblems.InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return await runAsync(account.AccountId, operationId);
    }

    public static bool TryReadOperationId(string? operationIdHeader, out Guid operationId) =>
        Guid.TryParseExact(operationIdHeader, "D", out operationId) && operationId.Version == 4;

    private static IResult FromOperationResult(string? rejection) =>
        rejection is null ? TypedResults.NoContent() : SharingProblems.FromRejection(rejection);
}
