using System.Diagnostics;
using System.Diagnostics.CodeAnalysis;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Ai.Settings;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Admin;

internal static class AiModelEndpoints
{
    public static async Task<IResult> GetModelsAsync([FromServices] AiModelEditor editor, CancellationToken cancellationToken)
    {
        var overview = await editor.GetAllAsync(cancellationToken);
        return TypedResults.Ok(
            new AiModelListResponse(
                (int)Math.Ceiling(AiModelEditor.AppliesWithin.TotalSeconds),
                [.. overview.Models.Select(model => new AiModelResponse(model.ActionKind.Key, CreateResponse(model.Model)))],
                [
                    .. overview.Changes.Select(change => new AiModelChangeResponse(
                        change.ActionKind,
                        CreateResponse(change.OldModel),
                        CreateResponse(change.NewModel),
                        change.ChangedAt.ToUnixTimeMilliseconds(),
                        change.ChangedBy
                    )),
                ]
            )
        );
    }

    public static async Task<IResult> ChangeModelAsync(
        HttpContext httpContext,
        string actionKind,
        [FromBody] AiModelChangeRequest? request,
        [FromServices] AiModelEditor editor,
        CancellationToken cancellationToken
    )
    {
        if (
            request is not { Model: { Provider: { } provider } entered, ExpectedModel: null or { Provider: not null, Model: not null } }
            || !AiProviders.All.Contains(provider)
            || AiModelFormat.FindModel(entered.Model) is not { } modelId
        )
        {
            return CommonProblems.InvalidRequest();
        }

        if (!CreditActionKind.TryGet(actionKind, out var kind))
        {
            return TypedResults.Problem(statusCode: StatusCodes.Status404NotFound, type: ProblemTypes.AiActionNotFound);
        }

        var model = new AiModelChoice(provider, modelId);
        var expectedModel = request.ExpectedModel is { Provider: { } expectedProvider, Model: { } expectedModelId }
            ? new AiModelChoice(expectedProvider, expectedModelId)
            : null;
        var accountId = httpContext.Features.GetRequiredFeature<AccountFeature>().AccountId;
        var change = await editor.ChangeAsync(kind, model, expectedModel, accountId, cancellationToken);
        return change switch
        {
            { Status: AiSettingsChangeStatus.Stored } => TypedResults.Ok(new AiModelResponse(kind.Key, CreateResponse(model))),
            { Status: AiSettingsChangeStatus.NotAccepted, Reason: { } reason } => TypedResults.Problem(
                statusCode: StatusCodes.Status400BadRequest,
                type: ProblemTypes.AiModelNotAccepted,
                extensions: new Dictionary<string, object?> { ["reason"] = reason }
            ),
            { Status: AiSettingsChangeStatus.ProviderUnavailable } => TypedResults.Problem(
                statusCode: StatusCodes.Status502BadGateway,
                type: ProblemTypes.AiProviderUnavailable
            ),
            { Status: AiSettingsChangeStatus.Conflict } => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.AiModelChanged
            ),
            { Status: AiSettingsChangeStatus.AccountGone } => CommonProblems.AccountGone(),
            _ => throw new UnreachableException(),
        };
    }

    [return: NotNullIfNotNull(nameof(model))]
    private static AiModelChoiceResponse? CreateResponse(AiModelChoice? model) =>
        model is null ? null : new AiModelChoiceResponse(model.Provider, model.Model);
}
