using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AiUsageEndpoints
{
    public static async Task<IResult> GetUsageAsync(
        DateOnly? from,
        DateOnly? to,
        [FromServices] AiUsageReport report,
        [FromServices] TimeProvider timeProvider,
        CancellationToken cancellationToken
    ) =>
        AiUsagePeriod.Find(from, to, timeProvider) is { } period
            ? TypedResults.Ok(await report.CreateAsync(period.From, period.To, cancellationToken))
            : CommonProblems.InvalidRequest();
}
