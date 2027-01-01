using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AdminChangeLogEndpoints
{
    public static async Task<IResult> ReadChangeLogAsync(
        [FromBody] AdminChangeLogRequest? request,
        [FromServices] AdminChangeLogReader reader,
        CancellationToken cancellationToken
    )
    {
        AdminChangeLogPosition? before = null;
        if (
            request is null
            || (request.Area is not null && !reader.IsArea(request.Area))
            || (request.Cursor is not null && !AdminChangeLogCursor.TryDecode(request.Cursor, out before))
        )
        {
            return CommonProblems.InvalidRequest();
        }

        return TypedResults.Ok(await reader.ReadAsync(request.Area, request.ChangedByAccountId, before, cancellationToken));
    }

    public static async Task<IResult> ListAuthorsAsync([FromServices] AdminChangeLogReader reader, CancellationToken cancellationToken) =>
        TypedResults.Ok(new AdminAccountListResponse(await reader.ListAuthorsAsync(cancellationToken)));
}
