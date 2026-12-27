using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Ai.Settings;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Data.Ai;

namespace Murmli.Backend.Api.Admin;

internal static class AiKeyEndpoints
{
    private const int MaximumNameLength = 100;

    public static async Task<IResult> GetKeysAsync([FromServices] AiKeyEditor editor, CancellationToken cancellationToken)
    {
        var overview = await editor.GetAllAsync(cancellationToken);
        return TypedResults.Ok(
            new AiKeyListResponse(
                (int)Math.Ceiling(AiKeyEditor.AppliesWithin.TotalSeconds),
                [.. overview.Keys.Select(CreateResponse)],
                [
                    .. overview.Changes.Select(change => new AiKeyChangeResponse(
                        change.Provider,
                        change.Name,
                        change.LastCharacters,
                        change.OldPosition,
                        change.NewPosition,
                        change.ChangedAt.ToUnixTimeMilliseconds(),
                        change.ChangedBy
                    )),
                ]
            )
        );
    }

    public static async Task<IResult> AddKeyAsync(
        HttpContext httpContext,
        [FromBody] AiKeyAdditionRequest? request,
        [FromServices] AiKeyEditor editor,
        CancellationToken cancellationToken
    ) =>
        request is { Provider: { } provider, Key: { } key, ExpectedKeyIds: { } expectedKeyIds }
        && AiProviders.All.Contains(provider)
        && AiKeyFormat.IsKey(key)
        && FindName(request.Name, key) is { } name
            ? CreateResult(await editor.AddAsync(provider, name, key, expectedKeyIds, GetAccountId(httpContext), cancellationToken))
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> MoveKeyAsync(
        HttpContext httpContext,
        Guid keyId,
        [FromBody] AiKeyMoveRequest? request,
        [FromServices] AiKeyEditor editor,
        CancellationToken cancellationToken
    ) =>
        request is { Position: { } position, ExpectedKeyIds: { } expectedKeyIds } && position >= 1 && position <= expectedKeyIds.Count
            ? CreateResult(await editor.MoveAsync(keyId, position, expectedKeyIds, GetAccountId(httpContext), cancellationToken))
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> RemoveKeyAsync(
        HttpContext httpContext,
        Guid keyId,
        [FromBody] AiKeyRemovalRequest? request,
        [FromServices] AiKeyEditor editor,
        CancellationToken cancellationToken
    ) =>
        request is { ExpectedKeyIds: { } expectedKeyIds }
            ? CreateResult(await editor.RemoveAsync(keyId, expectedKeyIds, GetAccountId(httpContext), cancellationToken))
            : CommonProblems.InvalidRequest();

    private static Guid GetAccountId(HttpContext httpContext) => httpContext.Features.GetRequiredFeature<AccountFeature>().AccountId;

    // The name is stored and shown in clear text, a key pasted into the wrong field must not end up there. PostgreSQL text cannot store '\0'
    private static string? FindName(string? name, string key) =>
        name?.Trim() is { Length: > 0 and <= MaximumNameLength } trimmed
        && !trimmed.Contains('\0')
        && !trimmed.Contains(key, StringComparison.OrdinalIgnoreCase)
        && !AiKeyFormat.ContainsKey(trimmed)
            ? trimmed
            : null;

    private static AiKeyResponse CreateResponse(AiKeyInfo key) => new(key.Id, key.Provider, key.Name, key.LastCharacters, key.IsReadable);

    private static IResult CreateResult(AiKeyChangeResult change) =>
        change switch
        {
            { Status: AiSettingsChangeStatus.Stored, Key: { } key } => TypedResults.Ok(CreateResponse(key)),
            { Status: AiSettingsChangeStatus.Stored } => TypedResults.NoContent(),
            { Status: AiSettingsChangeStatus.NotAccepted, Reason: { } reason } => TypedResults.Problem(
                statusCode: StatusCodes.Status400BadRequest,
                type: ProblemTypes.AiKeyNotAccepted,
                extensions: new Dictionary<string, object?> { ["reason"] = reason }
            ),
            { Status: AiSettingsChangeStatus.ProviderUnavailable } => TypedResults.Problem(
                statusCode: StatusCodes.Status502BadGateway,
                type: ProblemTypes.AiProviderUnavailable
            ),
            { Status: AiSettingsChangeStatus.Conflict } => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AiKeysChanged
            ),
            { Status: AiSettingsChangeStatus.AccountGone } => CommonProblems.AccountGone(),
            _ => throw new UnreachableException(),
        };
}
