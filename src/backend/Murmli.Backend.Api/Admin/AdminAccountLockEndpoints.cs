using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AdminAccountLockEndpoints
{
    public static async Task<IResult> ListLockedAsync([FromServices] AdminAccountReader reader, CancellationToken cancellationToken) =>
        TypedResults.Ok(new AdminAccountListResponse(await reader.ListLockedAsync(cancellationToken)));

    public static async Task<IResult> GetLockAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountRequest? request,
        [FromServices] AdminAccountLockEditor editor,
        CancellationToken cancellationToken
    ) =>
        request?.AccountId is { } accountId
            ? AdminAccountEndpoints.FoundOrMissing(
                await editor.FindAsync(accountId, cancellationToken),
                accountId,
                AdminAccountEndpoints.GetOwnAccountId(httpContext)
            )
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> ChangeLockAsync(
        HttpContext httpContext,
        [FromBody] AdminLockChangeRequest? request,
        [FromServices] AdminAccountLockEditor editor,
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
            : AdminAccountEndpoints.ChangeRefused(result, ProblemTypes.AccountLockChanged);
    }
}
