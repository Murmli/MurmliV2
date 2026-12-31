using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AdminAccountAiUsageEndpoints
{
    public static async Task<IResult> GetAiUsageAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountAiUsageRequest? request,
        [FromServices] AdminAccountReader reader,
        [FromServices] AdminAccountAiUsageReport report,
        [FromServices] TimeProvider timeProvider,
        CancellationToken cancellationToken
    )
    {
        if (request?.AccountId is not { } accountId || AiUsagePeriod.Find(request.From, request.To, timeProvider) is not { } period)
        {
            return CommonProblems.InvalidRequest();
        }

        var usage = await report.CreateAsync(accountId, period.From, period.To, cancellationToken);
        // Only after the count, otherwise an account deleted in between looks as if it had never used the AI
        return await reader.FindAsync(accountId, cancellationToken) is null
            ? AdminAccountEndpoints.AccountMissing(accountId, AdminAccountEndpoints.GetOwnAccountId(httpContext))
            : TypedResults.Ok(usage);
    }
}
