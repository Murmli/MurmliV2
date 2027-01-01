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
            ? AdminAccountEndpoints.FoundOrMissing(
                await editor.FindAsync(accountId, cancellationToken),
                accountId,
                AdminAccountEndpoints.GetOwnAccountId(httpContext)
            )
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
        var result = await editor.ChangeAsync(accountId, isGranted, ownAccountId, cancellationToken);
        return result == AdminAccountChangeResult.Stored
            ? AdminAccountEndpoints.FoundOrMissing(await editor.FindAsync(accountId, cancellationToken), accountId, ownAccountId)
            : AdminAccountEndpoints.ChangeRefused(result, ProblemTypes.AdminRoleChanged);
    }
}
