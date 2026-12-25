using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;

namespace Murmli.Backend.Api.Admin;

internal static class AiModelPriceEndpoints
{
    private const int MaximumModelLength = 200;

    private const decimal MaximumAmount = 999_999.999999m;

    private const int MaximumDecimals = 6;

    public static async Task<IResult> GetPricesAsync([FromServices] AiModelPriceEditor editor, CancellationToken cancellationToken) =>
        TypedResults.Ok(await editor.GetAllAsync(cancellationToken));

    public static async Task<IResult> AddPriceAsync(
        HttpContext httpContext,
        [FromBody] AiModelPriceAdditionRequest? request,
        [FromServices] AiModelPriceEditor editor,
        CancellationToken cancellationToken
    ) =>
        FindModel(request?.Model) is { } model && FindState(request?.State) is { } state
            ? CreateResult(await editor.AddAsync(model, state, GetAccountId(httpContext), cancellationToken))
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> ChangePriceAsync(
        HttpContext httpContext,
        Guid priceId,
        [FromBody] AiModelPriceChangeRequest? request,
        [FromServices] AiModelPriceEditor editor,
        CancellationToken cancellationToken
    ) =>
        FindState(request?.State) is { } state && FindState(request?.ExpectedState) is { } expectedState
            ? CreateResult(await editor.ChangeAsync(priceId, state, expectedState, GetAccountId(httpContext), cancellationToken))
            : CommonProblems.InvalidRequest();

    public static async Task<IResult> DeletePriceAsync(
        HttpContext httpContext,
        Guid priceId,
        [FromBody] AiModelPriceDeletionRequest? request,
        [FromServices] AiModelPriceEditor editor,
        CancellationToken cancellationToken
    ) =>
        FindState(request?.ExpectedState) is { } expectedState
            ? CreateResult(await editor.DeleteAsync(priceId, expectedState, GetAccountId(httpContext), cancellationToken))
            : CommonProblems.InvalidRequest();

    private static Guid GetAccountId(HttpContext httpContext) => httpContext.Features.GetRequiredFeature<AccountFeature>().AccountId;

    // PostgreSQL text cannot store '\0'
    private static string? FindModel(string? model) =>
        model?.Trim() is { Length: > 0 and <= MaximumModelLength } trimmed && !trimmed.Contains('\0') ? trimmed : null;

    private static AiModelPriceState? FindState(AiModelPriceStateRequest? request) =>
        request is { ValidFrom: { } validFrom, InputPerMillionTokens: { } input, OutputPerMillionTokens: { } output }
        && IsAllowed(input)
        && IsAllowed(output)
            ? new AiModelPriceState(validFrom, input, output)
            : null;

    // By scale, since a number too small for a decimal arrives as 0 with all its decimals
    private static bool IsAllowed(decimal amount) => amount is >= 0 and <= MaximumAmount && amount.Scale <= MaximumDecimals;

    private static IResult CreateResult(AiModelPriceChangeResult change) =>
        change switch
        {
            { Status: AiModelPriceChangeStatus.Stored, Price: { } price } => TypedResults.Ok(price),
            { Status: AiModelPriceChangeStatus.Stored } => TypedResults.NoContent(),
            { Status: AiModelPriceChangeStatus.PriceNotFound } => TypedResults.Problem(
                statusCode: StatusCodes.Status404NotFound,
                type: ProblemTypes.AiModelPriceNotFound
            ),
            { Status: AiModelPriceChangeStatus.PriceExists } => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AiModelPriceExists
            ),
            { Status: AiModelPriceChangeStatus.Conflict } => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AiModelPriceChanged
            ),
            { Status: AiModelPriceChangeStatus.AccountGone } => CommonProblems.AccountGone(),
            _ => throw new UnreachableException(),
        };
}
