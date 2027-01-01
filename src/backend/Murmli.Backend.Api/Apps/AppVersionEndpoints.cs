using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Database;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Apps;

internal static class AppVersionEndpoints
{
    public static async Task<IResult> GetSupportAsync(
        HttpContext httpContext,
        [FromServices] MinimumAppVersionReader reader,
        [FromServices] IOptions<DatabaseOptions> databaseOptions
    )
    {
        httpContext.Response.Headers.CacheControl = "no-store";
        if (AppRelease.Find(httpContext.Request.Headers) is not { } release)
        {
            return CommonProblems.InvalidRequest();
        }

        return await reader.IsSupportedAsync(release) is { } isSupported
            ? TypedResults.Ok(new AppVersionResponse(isSupported))
            : new ServiceUnavailableProblem(databaseOptions.Value.UnavailableRetryAfter);
    }
}
