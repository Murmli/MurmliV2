using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Sync.Membership;

namespace Murmli.Backend.Api.Sharing;

internal static class SharingProblems
{
    public static IResult FromRejection(string reason) =>
        reason switch
        {
            SyncMembershipRejection.ScopeNotFound => Problem(StatusCodes.Status404NotFound, ProblemTypes.ScopeNotFound),
            SyncMembershipRejection.NotScopeOwner => Problem(StatusCodes.Status403Forbidden, ProblemTypes.NotScopeOwner),
            SyncMembershipRejection.OwnerCannotLeave => Problem(StatusCodes.Status409Conflict, ProblemTypes.OwnerCannotLeave),
            SyncMembershipRejection.MemberNotFound => Problem(StatusCodes.Status404NotFound, ProblemTypes.MemberNotFound),
            SyncMembershipRejection.ScopeFull => Problem(StatusCodes.Status409Conflict, ProblemTypes.ScopeFull),
            SyncMembershipRejection.MembershipLimitReached => Problem(StatusCodes.Status409Conflict, ProblemTypes.MembershipLimitReached),
            SyncMembershipRejection.OwnedScopeLimitReached => Problem(StatusCodes.Status409Conflict, ProblemTypes.OwnedScopeLimitReached),
            SyncMembershipRejection.OwnershipOfferNotFound => Problem(StatusCodes.Status404NotFound, ProblemTypes.OwnershipOfferNotFound),
            SyncMembershipRejection.InvitationNotFound => Problem(StatusCodes.Status404NotFound, ProblemTypes.InvitationNotFound),
            SyncMembershipRejection.InvitationExpired => Problem(StatusCodes.Status410Gone, ProblemTypes.InvitationExpired),
            SyncMembershipRejection.InvitationLimitReached => Problem(StatusCodes.Status409Conflict, ProblemTypes.InvitationLimitReached),
            SyncMembershipRejection.AccountLocked => Problem(StatusCodes.Status403Forbidden, ProblemTypes.AccountLocked),
            SyncMembershipRejection.AccountMayNotShare => Problem(StatusCodes.Status403Forbidden, ProblemTypes.AccountMayNotShare),
            SyncMembershipRejection.AccountMayNotTakeOverOwnership => Problem(
                StatusCodes.Status403Forbidden,
                ProblemTypes.AccountMayNotTakeOverOwnership
            ),
            SyncMembershipRejection.AccountGone => Problem(StatusCodes.Status410Gone, ProblemTypes.AccountGone),
            SyncMembershipRejection.OperationConflict => Problem(StatusCodes.Status400BadRequest, ProblemTypes.InvalidRequest),
            _ => throw new UnreachableException(),
        };

    private static IResult Problem(int statusCode, string type) => TypedResults.Problem(statusCode: statusCode, type: type);
}
