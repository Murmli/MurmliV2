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
            SyncMembershipRejection.InvitationLimitReached => Problem(StatusCodes.Status409Conflict, ProblemTypes.InvitationLimitReached),
            _ => throw new UnreachableException(),
        };

    private static IResult Problem(int statusCode, string type) => TypedResults.Problem(statusCode: statusCode, type: type);
}
