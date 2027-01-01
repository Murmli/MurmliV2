using Microsoft.AspNetCore.Http;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Apps;

internal sealed class AppVersionMiddleware(RequestDelegate next, MinimumAppVersionReader reader)
{
    public async Task InvokeAsync(HttpContext context)
    {
        if (AppRelease.Find(context.Request.Headers) is not { } release || await reader.IsSupportedAsync(release) is not false)
        {
            await next(context);
            return;
        }

        await TypedResults.Problem(statusCode: StatusCodes.Status403Forbidden, type: ProblemTypes.AppVersionUnsupported).ExecuteAsync(context);
    }
}
