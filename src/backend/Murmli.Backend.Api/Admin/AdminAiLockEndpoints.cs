using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AdminAiLockEndpoints
{
    public static async Task<IResult> ListAiLockedAsync([FromServices] AdminAccountReader reader, CancellationToken cancellationToken) =>
        TypedResults.Ok(new AdminAccountListResponse(await reader.ListAiLockedAsync(cancellationToken)));

    public static async Task<IResult> GetAiLockAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountRequest? request,
        [FromServices] AdminAiLockEditor editor,
        CancellationToken cancellationToken
    ) =>
        request?.AccountId is { } accountId
            ? AdminAccountEndpoints.FoundOrMissing(
                await editor.FindAsync(accountId, cancellationToken),
                accountId,
                AdminAccountEndpoints.GetOwnAccountId(httpContext)
            )
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> ChangeAiLockAsync(
        HttpContext httpContext,
        [FromBody] AdminLockChangeRequest? request,
        [FromServices] AdminAiLockEditor editor,
        CancellationToken cancellationToken
    )
    {
        if (
            request is not { AccountId: { } accountId, IsLocked: { } isLocked }
            || AdminAccountEndpoints.FindReason(request.Reason) is not { } reason
        )
        {
            return CommonProblems.InvalidRequest();
        }

        var ownAccountId = AdminAccountEndpoints.GetOwnAccountId(httpContext);
        var result = await editor.ChangeAsync(accountId, isLocked, reason, ownAccountId, cancellationToken);
        return result == AdminAccountChangeResult.Stored
            ? AdminAccountEndpoints.FoundOrMissing(await editor.FindAsync(accountId, cancellationToken), accountId, ownAccountId)
            : AdminAccountEndpoints.ChangeRefused(result, ProblemTypes.AiLockChanged);
    }
}
