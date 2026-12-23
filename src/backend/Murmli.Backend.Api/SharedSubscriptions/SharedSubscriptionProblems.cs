using Microsoft.AspNetCore.Http;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Sharing;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal static class SharedSubscriptionProblems
{
    public static IResult FromRejection(string rejection) =>
        rejection switch
        {
            SharedSubscriptionRejection.NotPayer => Problem(StatusCodes.Status403Forbidden, ProblemTypes.NotSharedSubscriptionPayer),
            SharedSubscriptionRejection.PayerCannotJoin => Problem(StatusCodes.Status409Conflict, ProblemTypes.PayerCannotJoin),
            SharedSubscriptionRejection.RefundLocked => Problem(StatusCodes.Status409Conflict, ProblemTypes.AccountRefundLocked),
            SharedSubscriptionRejection.AlreadyShared => Problem(StatusCodes.Status409Conflict, ProblemTypes.AlreadyInSharedSubscription),
            SharedSubscriptionRejection.NotShared => Problem(StatusCodes.Status409Conflict, ProblemTypes.NotInSharedSubscription),
            SharedSubscriptionRejection.Full => Problem(StatusCodes.Status409Conflict, ProblemTypes.SharedSubscriptionFull),
            SharedSubscriptionRejection.JoinNotOpen => Problem(StatusCodes.Status404NotFound, ProblemTypes.SharedSubscriptionJoinNotOpen),
            SharedSubscriptionRejection.OfferNotOpen => Problem(StatusCodes.Status404NotFound, ProblemTypes.SharedSubscriptionOfferNotOpen),
            _ => SharingProblems.FromRejection(rejection),
        };

    public static IResult ConsentMissing() => Problem(StatusCodes.Status400BadRequest, ProblemTypes.ConsentMissing);

    private static IResult Problem(int statusCode, string type) => TypedResults.Problem(statusCode: statusCode, type: type);
}
