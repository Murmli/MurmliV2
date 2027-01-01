using System.Diagnostics;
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
            ? await CreateLockResultAsync(accountId, AdminAccountEndpoints.GetOwnAccountId(httpContext), editor, cancellationToken)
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
        return await editor.ChangeAsync(accountId, isLocked, reason, ownAccountId, cancellationToken) switch
        {
            AdminAccountChangeResult.Stored => await CreateLockResultAsync(accountId, ownAccountId, editor, cancellationToken),
            AdminAccountChangeResult.OwnAccount => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.OwnAccountNotAllowed
            ),
            AdminAccountChangeResult.AuthorGone => CommonProblems.AccountGone(),
            AdminAccountChangeResult.AccountMissing => AdminAccountEndpoints.AccountMissing(accountId, ownAccountId),
            AdminAccountChangeResult.Conflict => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AccountLockChanged
            ),
            AdminAccountChangeResult.AccountHasAdminRole => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AccountHasAdminRole
            ),
            _ => throw new UnreachableException(),
        };
    }

    private static async Task<IResult> CreateLockResultAsync(
        Guid accountId,
        Guid ownAccountId,
        AdminAccountLockEditor editor,
        CancellationToken cancellationToken
    ) =>
        await editor.FindAsync(accountId, cancellationToken) is { } accountLock
            ? TypedResults.Ok(accountLock)
            : AdminAccountEndpoints.AccountMissing(accountId, ownAccountId);
}
