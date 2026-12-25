using Microsoft.AspNetCore.Http;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccessMiddleware(RequestDelegate next)
{
    public Task InvokeAsync(HttpContext context) =>
        context.Features.Get<AccountFeature>() is { IsBeingDeleted: false, HasAdminAccess: true }
            ? next(context)
            : TypedResults.Problem(statusCode: StatusCodes.Status403Forbidden, type: ProblemTypes.AdminAccessMissing).ExecuteAsync(context);
}
