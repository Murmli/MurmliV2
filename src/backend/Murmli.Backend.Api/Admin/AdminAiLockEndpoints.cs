using System.Diagnostics;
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
            ? await CreateAiLockResultAsync(accountId, AdminAccountEndpoints.GetOwnAccountId(httpContext), editor, cancellationToken)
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
        return await editor.ChangeAsync(accountId, isLocked, reason, ownAccountId, cancellationToken) switch
        {
            AdminAccountChangeResult.Stored => await CreateAiLockResultAsync(accountId, ownAccountId, editor, cancellationToken),
            AdminAccountChangeResult.OwnAccount => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.OwnAccountNotAllowed
            ),
            AdminAccountChangeResult.AuthorGone => CommonProblems.AccountGone(),
            AdminAccountChangeResult.AccountMissing => AdminAccountEndpoints.AccountMissing(accountId, ownAccountId),
            AdminAccountChangeResult.Conflict => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AiLockChanged
            ),
            _ => throw new UnreachableException(),
        };
    }

    private static async Task<IResult> CreateAiLockResultAsync(
        Guid accountId,
        Guid ownAccountId,
        AdminAiLockEditor editor,
        CancellationToken cancellationToken
    ) =>
        await editor.FindAsync(accountId, cancellationToken) is { } aiLock
            ? TypedResults.Ok(aiLock)
            : AdminAccountEndpoints.AccountMissing(accountId, ownAccountId);
}
