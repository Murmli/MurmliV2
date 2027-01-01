using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AdminRoleEndpoints
{
    public static async Task<IResult> ListAdminsAsync([FromServices] AdminAccountReader reader, CancellationToken cancellationToken) =>
        TypedResults.Ok(new AdminAccountListResponse(await reader.ListAdminsAsync(cancellationToken)));

    public static async Task<IResult> GetRoleAsync(
        HttpContext httpContext,
        [FromBody] AdminAccountRequest? request,
        [FromServices] AdminRoleEditor editor,
        CancellationToken cancellationToken
    ) =>
        request?.AccountId is { } accountId
            ? await CreateRoleResultAsync(accountId, AdminAccountEndpoints.GetOwnAccountId(httpContext), editor, cancellationToken)
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> ChangeRoleAsync(
        HttpContext httpContext,
        [FromBody] AdminRoleChangeRequest? request,
        [FromServices] AdminRoleEditor editor,
        CancellationToken cancellationToken
    )
    {
        if (request is not { AccountId: { } accountId, IsGranted: { } isGranted })
        {
            return CommonProblems.InvalidRequest();
        }

        var ownAccountId = AdminAccountEndpoints.GetOwnAccountId(httpContext);
        return await editor.ChangeAsync(accountId, isGranted, ownAccountId, cancellationToken) switch
        {
            AdminAccountChangeResult.Stored => await CreateRoleResultAsync(accountId, ownAccountId, editor, cancellationToken),
            AdminAccountChangeResult.OwnAccount => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.OwnAccountNotAllowed
            ),
            AdminAccountChangeResult.AuthorGone => CommonProblems.AccountGone(),
            AdminAccountChangeResult.AccountMissing => AdminAccountEndpoints.AccountMissing(accountId, ownAccountId),
            AdminAccountChangeResult.Conflict => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AdminRoleChanged
            ),
            AdminAccountChangeResult.AccountLocked => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AccountIsLocked
            ),
            _ => throw new UnreachableException(),
        };
    }

    private static async Task<IResult> CreateRoleResultAsync(
        Guid accountId,
        Guid ownAccountId,
        AdminRoleEditor editor,
        CancellationToken cancellationToken
    ) =>
        await editor.FindAsync(accountId, cancellationToken) is { } role
            ? TypedResults.Ok(role)
            : AdminAccountEndpoints.AccountMissing(accountId, ownAccountId);
}
