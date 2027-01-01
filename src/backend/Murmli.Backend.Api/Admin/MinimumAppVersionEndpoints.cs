using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Apps;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Data.Apps;

namespace Murmli.Backend.Api.Admin;

internal static class MinimumAppVersionEndpoints
{
    public static async Task<IResult> ListAsync([FromServices] MinimumAppVersionEditor editor, CancellationToken cancellationToken) =>
        TypedResults.Ok(
            new MinimumAppVersionListResponse((int)MinimumAppVersionReader.CacheDuration.TotalSeconds, await editor.GetAsync(cancellationToken))
        );

    public static async Task<IResult> ChangeAsync(
        HttpContext httpContext,
        [FromRoute] string platform,
        [FromBody] MinimumAppVersionChangeRequest? request,
        [FromServices] MinimumAppVersionEditor editor,
        CancellationToken cancellationToken
    )
    {
        if (
            request is not { MinimumVersion: var minimumVersion, ExpectedMinimumVersion: var expectedMinimumVersion }
            || !AppPlatform.TryGet(platform, out var appPlatform)
            || minimumVersion == expectedMinimumVersion
            || (minimumVersion is not null && AppVersion.Find(minimumVersion) is null)
            || AdminAccountEndpoints.FindReason(request.Reason) is not { } reason
        )
        {
            return CommonProblems.InvalidRequest();
        }

        var status = await editor.ChangeAsync(
            appPlatform,
            minimumVersion,
            expectedMinimumVersion,
            reason,
            AdminAccountEndpoints.GetOwnAccountId(httpContext),
            cancellationToken
        );
        return status switch
        {
            MinimumAppVersionChangeStatus.Stored => await ListAsync(editor, cancellationToken),
            MinimumAppVersionChangeStatus.Conflict => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.MinimumAppVersionChanged
            ),
            MinimumAppVersionChangeStatus.AccountGone => CommonProblems.AccountGone(),
            _ => throw new UnreachableException(),
        };
    }
}
