using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Sync.Membership;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal static class SharedSubscriptionEndpoints
{
    private const string InvitationLinkPath = "family";

    public static async Task<IResult> GetStateAsync(
        HttpContext httpContext,
        [FromServices] SharedSubscriptionReader reader,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return TypedResults.Ok(await reader.ReadStateAsync(account.AccountId, cancellationToken));
    }

    public static async Task<IResult> GetOverviewAsync(
        HttpContext httpContext,
        [FromServices] SharedSubscriptionReader reader,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return await reader.ReadOverviewAsync(account.AccountId, cancellationToken) is { } overview
            ? TypedResults.Ok(overview)
            : SharedSubscriptionProblems.FromRejection(SharedSubscriptionRejection.NotPayer);
    }

    public static async Task<IResult> CreateInvitationAsync(
        HttpContext httpContext,
        [FromServices] SharedSubscriptionInvitations invitations,
        [FromServices] SharingRateLimiter rateLimiter,
        [FromServices] InvitationLinks invitationLinks,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!rateLimiter.TryAcquireInvitation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        var (secretHash, link) = invitationLinks.Create(InvitationLinkPath);
        var (rejection, invitation) = await invitations.CreateAsync(account.AccountId, secretHash, cancellationToken);
        return invitation is null
            ? SharedSubscriptionProblems.FromRejection(rejection!)
            : TypedResults.Ok(new CreatedInvitationResponse(invitation.Id, link, invitation.ExpiresAt.ToUnixTimeMilliseconds()));
    }

    public static async Task<IResult> RevokeInvitationAsync(
        HttpContext httpContext,
        Guid invitationId,
        [FromServices] SharedSubscriptionInvitations invitations,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return await invitations.RevokeAsync(account.AccountId, invitationId, cancellationToken)
            ? TypedResults.NoContent()
            : SharedSubscriptionProblems.FromRejection(SharedSubscriptionRejection.NotPayer);
    }

    public static async Task<IResult> PreviewInvitationAsync(
        HttpContext httpContext,
        [FromBody] InvitationSecretRequest? request,
        [FromServices] SharedSubscriptionInvitations invitations,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!rateLimiter.TryAcquireInvitationUse(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.Secret is not { } secret)
        {
            return SharingEndpoints.InvalidRequest();
        }

        if (!InvitationLinks.TryHash(secret, out var secretHash))
        {
            return SharedSubscriptionProblems.FromRejection(SyncMembershipRejection.InvitationNotFound);
        }

        var (rejection, preview) = await invitations.PreviewAsync(account.AccountId, secretHash, cancellationToken);
        return rejection is null ? TypedResults.Ok(preview) : SharedSubscriptionProblems.FromRejection(rejection);
    }

    public static async Task<IResult> RequestJoinAsync(
        HttpContext httpContext,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromBody] SharedSubscriptionJoinRequest? request,
        [FromServices] SharedSubscriptionMembership membership,
        [FromServices] SharedSubscriptionReader reader,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!SharingEndpoints.TryReadOperationId(operationIdHeader, out var operationId))
        {
            return SharingEndpoints.InvalidRequest();
        }

        if (!rateLimiter.TryAcquireInvitationUse(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        if (request?.Secret is not { } secret)
        {
            return SharingEndpoints.InvalidRequest();
        }

        if (request.Consent != true)
        {
            return SharedSubscriptionProblems.ConsentMissing();
        }

        if (!InvitationLinks.TryHash(secret, out var secretHash))
        {
            return SharedSubscriptionProblems.FromRejection(SyncMembershipRejection.InvitationNotFound);
        }

        return await membership.RequestJoinAsync(account.AccountId, operationId, secretHash, cancellationToken) is { } rejection
            ? SharedSubscriptionProblems.FromRejection(rejection)
            : TypedResults.Ok(await reader.ReadStateAsync(account.AccountId, cancellationToken));
    }

    public static Task<IResult> WithdrawJoinAsync(
        HttpContext httpContext,
        Guid joinId,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) => membership.WithdrawJoinAsync(accountId, operationId, joinId, cancellationToken)
        );

    public static Task<IResult> ApproveJoinAsync(
        HttpContext httpContext,
        Guid joinId,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) => membership.ApproveJoinAsync(accountId, operationId, joinId, cancellationToken)
        );

    public static Task<IResult> DeclineJoinAsync(
        HttpContext httpContext,
        Guid joinId,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) => membership.DeclineJoinAsync(accountId, operationId, joinId, cancellationToken)
        );

    public static Task<IResult> RemoveMemberAsync(
        HttpContext httpContext,
        Guid memberId,
        bool? removeFromLists,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) =>
                membership.RemoveMemberAsync(accountId, operationId, memberId, removeFromLists == true, cancellationToken)
        );

    public static Task<IResult> LeaveAsync(
        HttpContext httpContext,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionMembership membership,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) => membership.LeaveAsync(accountId, operationId, cancellationToken)
        );

    public static async Task<IResult> OfferScopeAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionOffers offers,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!SharingEndpoints.TryReadOperationId(operationIdHeader, out var operationId))
        {
            return SharingEndpoints.InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        var (rejection, offering) = await offers.OfferAsync(account.AccountId, operationId, scopeId, cancellationToken);
        return rejection is null ? TypedResults.Ok(offering) : SharedSubscriptionProblems.FromRejection(rejection);
    }

    public static Task<IResult> AcceptScopeOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionOffers offers,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) => offers.AcceptAsync(accountId, operationId, scopeId, cancellationToken)
        );

    public static Task<IResult> DeclineScopeOfferAsync(
        HttpContext httpContext,
        Guid scopeId,
        [FromHeader(Name = SharingEndpoints.OperationIdHeader)] string? operationIdHeader,
        [FromServices] SharedSubscriptionOffers offers,
        [FromServices] SharingRateLimiter rateLimiter,
        CancellationToken cancellationToken
    ) =>
        RunOperationAsync(
            httpContext,
            operationIdHeader,
            rateLimiter,
            (accountId, operationId) => offers.DeclineAsync(accountId, operationId, scopeId, cancellationToken)
        );

    private static async Task<IResult> RunOperationAsync(
        HttpContext httpContext,
        string? operationIdHeader,
        SharingRateLimiter rateLimiter,
        Func<Guid, Guid, Task<string?>> runAsync
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return SharingEndpoints.AccountGone();
        }

        if (!SharingEndpoints.TryReadOperationId(operationIdHeader, out var operationId))
        {
            return SharingEndpoints.InvalidRequest();
        }

        if (!rateLimiter.TryAcquireOperation(account.AccountId, out var retryAfter))
        {
            return new RateLimitedProblem(retryAfter);
        }

        return await runAsync(account.AccountId, operationId) is { } rejection
            ? SharedSubscriptionProblems.FromRejection(rejection)
            : TypedResults.NoContent();
    }
}
