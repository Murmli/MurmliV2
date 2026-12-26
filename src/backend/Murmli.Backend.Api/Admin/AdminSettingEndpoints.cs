using System.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Billing.Settings;

namespace Murmli.Backend.Api.Admin;

internal static class AdminSettingEndpoints
{
    public static async Task<IResult> GetSettingsAsync([FromServices] BillingSettingsEditor editor, CancellationToken cancellationToken)
    {
        var settings = await editor.GetAllAsync(cancellationToken);
        return TypedResults.Ok(
            new AdminSettingListResponse((int)Math.Ceiling(editor.AppliesWithin.TotalSeconds), [.. settings.Select(CreateResponse)])
        );
    }

    public static async Task<IResult> ChangeSettingAsync(
        HttpContext httpContext,
        string name,
        [FromBody] AdminSettingChangeRequest? request,
        [FromServices] BillingSettingsEditor editor,
        CancellationToken cancellationToken
    )
    {
        if (request?.Value is null)
        {
            return CommonProblems.InvalidRequest();
        }

        var accountId = httpContext.Features.GetRequiredFeature<AccountFeature>().AccountId;
        var change = await editor.ChangeAsync(name, request.Value, request.ExpectedValue, accountId, cancellationToken);
        return change switch
        {
            { Status: BillingSettingChangeStatus.Stored, State: { } state } => TypedResults.Ok(CreateResponse(state)),
            { Status: BillingSettingChangeStatus.ValueInvalid } => TypedResults.Problem(
                statusCode: StatusCodes.Status400BadRequest,
                type: ProblemTypes.SettingValueInvalid
            ),
            { Status: BillingSettingChangeStatus.SettingNotFound } => SettingNotFound(),
            { Status: BillingSettingChangeStatus.Conflict } => TypedResults.Problem(
                statusCode: StatusCodes.Status409Conflict,
                type: ProblemTypes.SettingChanged
            ),
            { Status: BillingSettingChangeStatus.AccountGone } => CommonProblems.AccountGone(),
            _ => throw new UnreachableException(),
        };
    }

    public static async Task<IResult> ListSettingChangesAsync(
        string name,
        [FromServices] BillingSettingsEditor editor,
        CancellationToken cancellationToken
    ) =>
        await editor.FindChangesAsync(name, cancellationToken) is { } changes
            ? TypedResults.Ok(
                new AdminSettingChangeListResponse(
                    [
                        .. changes.Select(change => new AdminSettingChangeResponse(
                            change.OldValue,
                            change.NewValue,
                            change.ChangedAt.ToUnixTimeMilliseconds(),
                            change.ChangedBy
                        )),
                    ]
                )
            )
            : SettingNotFound();

    private static AdminSettingResponse CreateResponse(BillingSettingState state) =>
        new(state.Name, state.Kind.Key, state.Minimum, state.Maximum, state.Value, state.StoredValue, state.IsValid);

    private static ProblemHttpResult SettingNotFound() =>
        TypedResults.Problem(statusCode: StatusCodes.Status404NotFound, type: ProblemTypes.SettingNotFound);
}
