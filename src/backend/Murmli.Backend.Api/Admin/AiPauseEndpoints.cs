using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Ai.Settings;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.ShoppingLists;

namespace Murmli.Backend.Api.Admin;

internal static class AiPauseEndpoints
{
    public static async Task<IResult> GetPauseAsync([FromServices] AiPauseEditor editor, CancellationToken cancellationToken)
    {
        var overview = await editor.GetAsync(cancellationToken);
        return TypedResults.Ok(
            new AiPauseResponse(
                overview.IsPaused,
                (int)Math.Ceiling(ItemRefinementService.PollInterval.TotalSeconds),
                [
                    .. overview.Changes.Select(change => new AiPauseChangeResponse(
                        change.IsPaused,
                        change.Reason,
                        change.ChangedAt.ToUnixTimeMilliseconds(),
                        change.ChangedBy
                    )),
                ]
            )
        );
    }

    public static async Task<IResult> ChangePauseAsync(
        HttpContext httpContext,
        [FromBody] AiPauseChangeRequest? request,
        [FromServices] AiPauseEditor editor,
        CancellationToken cancellationToken
    )
    {
        if (request is not { IsPaused: { } isPaused } || AdminAccountEndpoints.FindReason(request.Reason) is not { } reason)
        {
            return CommonProblems.InvalidRequest();
        }

        return await editor.ChangeAsync(isPaused, reason, AdminAccountEndpoints.GetOwnAccountId(httpContext), cancellationToken) switch
        {
            AiSettingsChangeStatus.Stored => await GetPauseAsync(editor, cancellationToken),
            AiSettingsChangeStatus.Conflict => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AiPauseChanged
            ),
            AiSettingsChangeStatus.AccountGone => CommonProblems.AccountGone(),
            _ => throw new UnreachableException(),
        };
    }
}
