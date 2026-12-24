using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;

namespace Murmli.Backend.Api.Problems;

internal static class CommonProblems
{
    public static ProblemHttpResult AccountGone() => TypedResults.Problem(statusCode: StatusCodes.Status410Gone, type: ProblemTypes.AccountGone);

    public static ProblemHttpResult InvalidRequest() =>
        TypedResults.Problem(statusCode: StatusCodes.Status400BadRequest, type: ProblemTypes.InvalidRequest);
}
