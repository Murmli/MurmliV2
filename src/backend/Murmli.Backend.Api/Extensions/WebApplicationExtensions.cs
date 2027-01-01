using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Apps;
using Murmli.Backend.Api.Credits;
using Murmli.Backend.Api.Database;
using Murmli.Backend.Api.Live;
using Murmli.Backend.Api.Products;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Api.Subscriptions;
using Murmli.Backend.Api.Sync;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Extensions;

public static class WebApplicationExtensions
{
    public static void UseApi(this WebApplication application)
    {
        // A preflight carries no token and must be answered before authorization
        application.UseCors();
        // Before the authentication, an app that is too old would otherwise only see that its sign-in has expired
        application.UseMiddleware<AppVersionMiddleware>();
        application.UseAuthentication();
        application.UseAuthorization();
        application.UseMiddleware<UserTelemetryMiddleware>();
        // Inside the UserId scope, otherwise unhandled exceptions are logged without it
        application.UseExceptionHandler();
        // On the path instead of the group, so it also covers an endpoint mapped outside the group and runs before the binding
        application.UseWhen(
            context => context.Request.Path.StartsWithSegments("/v1/admin", StringComparison.OrdinalIgnoreCase),
            branch => branch.UseMiddleware<AdminAccessMiddleware>()
        );

        application.MapHealthChecks("/health").AllowAnonymous();
        // Skips the whole pipeline, so neither AppVersionMiddleware nor the account of a token stands before the answer
        application.MapGet("/app-version", AppVersionEndpoints.GetSupportAsync).AllowAnonymous().ExcludeFromDescription().ShortCircuit();

        var version1 = application.MapGroup("/v1");
        var databaseEndpoints = version1
            .MapGroup("")
            .AddEndpointFilter<DatabaseDisturbanceFilter>()
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable);
        var sharingEndpoints = databaseEndpoints
            .MapGroup("")
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests);
        var adminEndpoints = databaseEndpoints.MapGroup("/admin").ProducesProblem(StatusCodes.Status403Forbidden);
        databaseEndpoints.MapGet("/users/me", UserEndpoints.GetMeAsync);
        databaseEndpoints.MapDelete("/users/me", UserEndpoints.DeleteMeAsync);
        databaseEndpoints
            .MapPut("/users/me/display-name", UserEndpoints.SetDisplayNameAsync)
            .Produces<UserResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Sets or confirms the display name of the account. The rules for names, the daily limit of changes and the problem types are described in docs/api.md."
            );
        databaseEndpoints
            .MapPost("/users/me/purchases", SubscriptionEndpoints.ReportPurchaseAsync)
            .Produces<PurchaseReportResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status502BadGateway)
            .WithDescription(
                "Makes the backend fetch the subscriptions of the account after a purchase or a restore. The limit and the problem types are described in docs/api.md."
            );
        databaseEndpoints
            .MapPost("/revenuecat/events", SubscriptionEndpoints.ReceiveEventAsync)
            .AllowAnonymous()
            .ExcludeFromDescription()
            .WithMetadata(new RequestSizeLimitAttribute(SubscriptionEndpoints.MaximumEventBytes));
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/invitations", SharingEndpoints.CreateInvitationAsync)
            .Produces<CreatedInvitationResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Creates an invitation link to a shared scope the account owns. The link, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapGet("/scopes/{scopeId}/invitations", SharingEndpoints.ListInvitationsAsync)
            .Produces<InvitationListResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Lists the valid invitations of a shared scope the account owns. The limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapDelete("/scopes/{scopeId}/invitations/{invitationId}", SharingEndpoints.RevokeInvitationAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Revokes an invitation of a shared scope the account owns, also one that is already ended or unknown. The limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/invitations/preview", SharingEndpoints.PreviewInvitationAsync)
            .Produces<InvitationPreviewResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Shows the shared scope an invitation leads to before joining. The secret, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/invitations/join", SharingEndpoints.JoinAsync)
            .Produces<JoinResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Joins the shared scope of an invitation. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapDelete("/scopes/{scopeId}/members/{memberId}", SharingEndpoints.RemoveMemberAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Removes a member from a shared scope the account owns and ends its open invitations. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/leave", SharingEndpoints.LeaveAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Leaves a shared scope the account is a member of but does not own. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/end-sharing", SharingEndpoints.EndSharingAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Removes every member from a shared scope the account owns and ends its open invitations. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPut("/scopes/{scopeId}/ownership-offer", SharingEndpoints.OfferOwnershipAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Offers the ownership of a shared scope the account owns to one of its members and replaces an open offer to another member. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapDelete("/scopes/{scopeId}/ownership-offer", SharingEndpoints.WithdrawOwnershipOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Withdraws the open ownership offer of a shared scope the account owns, also when there is none. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/ownership-offer/accept", SharingEndpoints.AcceptOwnershipOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Accepts the ownership offer the account holds in a shared scope: the account becomes the owner, the previous owner stays as a member and the open invitations end. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/ownership-offer/decline", SharingEndpoints.DeclineOwnershipOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Declines the ownership offer the account holds in a shared scope, also when there is none. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapGet("/shared-subscription", SharedSubscriptionEndpoints.GetStateAsync)
            .Produces<SharedSubscriptionStateResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Shows the role of the account in a shared subscription, what became of its own requests to join one and the lists offered to it. The limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapGet("/shared-subscription/overview", SharedSubscriptionEndpoints.GetOverviewAsync)
            .Produces<SharedSubscriptionOverviewResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .WithDescription(
                "Lists the valid invitations to the shared subscription the account pays, the joins waiting for its approval and its members. The limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/invitations", SharedSubscriptionEndpoints.CreateInvitationAsync)
            .Produces<CreatedInvitationResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .WithDescription(
                "Creates an invitation link to the subscription of the account, the first one opens the shared subscription. The link, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapDelete("/shared-subscription/invitations/{invitationId}", SharedSubscriptionEndpoints.RevokeInvitationAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .WithDescription(
                "Revokes an invitation to the shared subscription, also one that has already ended or is unknown. The limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/invitations/preview", SharedSubscriptionEndpoints.PreviewInvitationAsync)
            .Produces<SharedSubscriptionPreviewResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Shows the shared subscription an invitation leads to, or why the account cannot join it. The secret, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/joins", SharedSubscriptionEndpoints.RequestJoinAsync)
            .Produces<SharedSubscriptionStateResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Asks to join the shared subscription of an invitation, which its payer has to approve. The consent, the operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/joins/{joinId}/withdraw", SharedSubscriptionEndpoints.WithdrawJoinAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Withdraws a waiting join of the account. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/joins/{joinId}/approve", SharedSubscriptionEndpoints.ApproveJoinAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Approves a waiting join and makes its account a member of the shared subscription. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/joins/{joinId}/decline", SharedSubscriptionEndpoints.DeclineJoinAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Declines a waiting join. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapDelete("/shared-subscription/members/{memberId}", SharedSubscriptionEndpoints.RemoveMemberAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Removes a member from the shared subscription of the account, with removeFromLists also from every shared scope the account owns. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/shared-subscription/leave", SharedSubscriptionEndpoints.LeaveAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Leaves the shared subscription of the account, which dissolves it if the account is its payer. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPut("/scopes/{scopeId}/shared-subscription-offer", SharedSubscriptionEndpoints.OfferScopeAsync)
            .Produces<ScopeOfferingResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Offers a shared scope the account owns to every person of its shared subscription who is not in it, and replaces earlier offers of the scope. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/shared-subscription-offer/accept", SharedSubscriptionEndpoints.AcceptScopeOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .WithDescription(
                "Accepts the offer of a shared scope and joins it. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        sharingEndpoints
            .MapPost("/scopes/{scopeId}/shared-subscription-offer/decline", SharedSubscriptionEndpoints.DeclineScopeOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Declines the offer of a shared scope. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            );
        databaseEndpoints
            .MapGet("/credits", CreditEndpoints.GetCreditsAsync)
            .Produces<CreditsResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Returns the credit balance the account pays from with its origin, its lots, the quota of the running subscription period and the price per kind of action. The values and the problem types are described in docs/api.md."
            );
        databaseEndpoints
            .MapGet("/credits/bookings", CreditEndpoints.ListBookingsAsync)
            .Produces<CreditBookingListResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Lists the bookings of the credit balance page by page, the newest first. The values, the cursor and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/access", AdminEndpoints.GetAccess)
            .WithDescription(
                "Confirms that the account has access to the admin area. The access and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/change-log", AdminChangeLogEndpoints.ReadChangeLogAsync)
            .Produces<AdminChangeLogResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .WithDescription(
                "Lists the changes made in the admin area page by page, the newest first, all of them or only those of an area or an account. The values, the cursor and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/change-log/authors", AdminChangeLogEndpoints.ListAuthorsAsync)
            .Produces<AdminAccountListResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Lists the accounts that have made changes in the admin area. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/settings", AdminSettingEndpoints.GetSettingsAsync)
            .Produces<AdminSettingListResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Lists the billing settings with their kind, their range, the value in force and the stored one, and the time after which a change applies everywhere. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPut("/settings/{name}", AdminSettingEndpoints.ChangeSettingAsync)
            .Produces<AdminSettingResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Changes a billing setting if the stored value is still the expected one, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/settings/{name}/changes", AdminSettingEndpoints.ListSettingChangesAsync)
            .Produces<AdminSettingChangeListResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .WithDescription(
                "Lists the changes of a billing setting made in the admin area, the newest first. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/ai/usage", AiUsageEndpoints.GetUsageAsync)
            .Produces<AiUsageReportResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .WithDescription(
                "Sums the answers of the AI provider, their tokens and their costs over a period of German days, per day, model and kind of action. The default period, the limits, the values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/ai/prices", AiModelPriceEndpoints.GetPricesAsync)
            .Produces<AiModelPriceListResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Lists the prices of the AI models, their changes, the models that have answered and the configured models. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/ai/prices", AiModelPriceEndpoints.AddPriceAsync)
            .Produces<AiModelPriceResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Adds the price of an AI model from a day on, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPut("/ai/prices/{priceId}", AiModelPriceEndpoints.ChangePriceAsync)
            .Produces<AiModelPriceResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Corrects the day and the amounts of a price if its state is still the expected one, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapDelete("/ai/prices/{priceId}", AiModelPriceEndpoints.DeletePriceAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Deletes a price if its state is still the expected one, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/ai/keys", AiKeyEndpoints.GetKeysAsync)
            .Produces<AiKeyListResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Lists the keys of the AI providers in the order in which they are used, without the keys themselves, their changes, and the time after which a change applies everywhere. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/ai/keys", AiKeyEndpoints.AddKeyAsync)
            .Produces<AiKeyResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status502BadGateway)
            .WithDescription(
                "Tests a key at its AI provider, adds it as the last one if the keys are still the expected ones, and records the change. The values, the reasons of a refusal and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPut("/ai/keys/{keyId}/position", AiKeyEndpoints.MoveKeyAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Moves a key to another position if the keys are still the expected ones, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapDelete("/ai/keys/{keyId}", AiKeyEndpoints.RemoveKeyAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Removes a key if the keys are still the expected ones, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/ai/models", AiModelEndpoints.GetModelsAsync)
            .Produces<AiModelListResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Lists the AI model of each kind of action, the changes of the models, and the time after which a change applies everywhere. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPut("/ai/models/{actionKind}", AiModelEndpoints.ChangeModelAsync)
            .Produces<AiModelResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status502BadGateway)
            .WithDescription(
                "Tests an AI model with the request of the action, stores it if the model of the action is still the expected one, and records the change. The values, the reasons of a refusal and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/ai/pause", AiPauseEndpoints.GetPauseAsync)
            .Produces<AiPauseResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Tells whether the AI is paused for all accounts, with the log of its changes and the time after which a change applies everywhere. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/ai/pause-changes", AiPauseEndpoints.ChangePauseAsync)
            .Produces<AiPauseResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Pauses the AI for all accounts or starts it again, and records the change with its reason. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/app/minimum-versions", MinimumAppVersionEndpoints.ListAsync)
            .Produces<MinimumAppVersionListResponse>(StatusCodes.Status200OK)
            .WithDescription(
                "Lists the minimum version of the app per platform, with the log of its changes and the time after which a change applies everywhere. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPut("/app/minimum-versions/{platform}", MinimumAppVersionEndpoints.ChangeAsync)
            .Produces<MinimumAppVersionListResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Sets, changes or removes the minimum version of the app on a platform if it is still the expected one, and records the change with its reason. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/search", AdminAccountEndpoints.SearchAsync)
            .Produces<AdminAccountSearchResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .WithDescription(
                "Finds accounts by their ID or a part of their display name, with their credit balance. The term, the order, the limit and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/credit-bookings", AdminAccountEndpoints.ListCreditBookingsAsync)
            .Produces<AdminCreditBookingsResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Lists the bookings of the own credit balance of an account page by page, the newest first. The values, the cursor and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/subscriptions", AdminAccountSubscriptionEndpoints.GetSubscriptionsAsync)
            .Produces<AdminAccountSubscriptionsResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Shows the stored subscriptions of an account, the newest period first. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/subscription-refreshes", AdminAccountSubscriptionEndpoints.RefreshSubscriptionsAsync)
            .Produces<AdminSubscriptionRefreshResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status502BadGateway)
            .WithDescription(
                "Fetches the subscriptions of an account from RevenueCat, stores them and shows them. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/credit-corrections", AdminAccountEndpoints.CorrectCreditsAsync)
            .Produces<AdminAccountResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Adds credits to the own balance of an account or takes some from it, and records who did it and why. The operation ID, the limits and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/accounts/admins", AdminRoleEndpoints.ListAdminsAsync)
            .Produces<AdminAccountListResponse>(StatusCodes.Status200OK)
            .WithDescription("Lists the accounts with access to the admin area. The order and the problem types are described in docs/api.md.");
        adminEndpoints
            .MapPost("/accounts/admin-role", AdminRoleEndpoints.GetRoleAsync)
            .Produces<AdminRoleResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Shows whether an account has access to the admin area, and every time that was changed through the API, the newest first. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/admin-role-changes", AdminRoleEndpoints.ChangeRoleAsync)
            .Produces<AdminRoleResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Gives another account access to the admin area or takes it away if the account does not already have the wanted state, and records the change. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/accounts/ai-locked", AdminAiLockEndpoints.ListAiLockedAsync)
            .Produces<AdminAccountListResponse>(StatusCodes.Status200OK)
            .WithDescription("Lists the accounts whose AI is locked. The order and the problem types are described in docs/api.md.");
        adminEndpoints
            .MapPost("/accounts/ai-lock", AdminAiLockEndpoints.GetAiLockAsync)
            .Produces<AdminAiLockResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Shows whether the AI of an account is locked, and every time that was changed, the newest first. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/ai-lock-changes", AdminAiLockEndpoints.ChangeAiLockAsync)
            .Produces<AdminAiLockResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Locks the AI of another account or lifts the lock if the account does not already have the wanted state, and records the change with its reason. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapGet("/accounts/locked", AdminAccountLockEndpoints.ListLockedAsync)
            .Produces<AdminAccountListResponse>(StatusCodes.Status200OK)
            .WithDescription("Lists the accounts that are locked. The order and the problem types are described in docs/api.md.");
        adminEndpoints
            .MapPost("/accounts/lock", AdminAccountLockEndpoints.GetLockAsync)
            .Produces<AdminAccountLockResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Shows whether an account is locked, whether it has the role admin, which rules a lock out, and every time the lock was changed, the newest first. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/lock-changes", AdminAccountLockEndpoints.ChangeLockAsync)
            .Produces<AdminAccountLockResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Locks another account or lifts the lock if the account does not already have the wanted state, and records the change with its reason. The values and the problem types are described in docs/api.md."
            );
        adminEndpoints
            .MapPost("/accounts/ai-usage", AdminAccountAiUsageEndpoints.GetAiUsageAsync)
            .Produces<AdminAccountAiUsageResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .WithDescription(
                "Counts the AI orders an account has started over a period of German days, per day and in total. What counts, the default period, the limits, the values and the problem types are described in docs/api.md."
            );
        version1.MapGet("/products", ProductEndpoints.SearchAsync);
        var syncOptions = application.Services.GetRequiredService<IOptions<SyncOptions>>().Value;
        version1
            .MapPost("/sync", SyncEndpoints.SyncAsync)
            .Accepts<SyncRequest>("application/json")
            .Produces<SyncResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status413PayloadTooLarge)
            .ProducesProblem(StatusCodes.Status415UnsupportedMediaType)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Processes the device's waiting commands and returns the changes since its token. The contract, the fields per data type and the problem types are described in docs/sync.md."
            )
            .WithMetadata(new RequestSizeLimitAttribute(syncOptions.MaxRequestBytes));
        version1
            .MapGet("/sync/live", LiveEndpoints.Connect)
            .Produces<string>(StatusCodes.Status200OK, "text/event-stream")
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .WithDescription(
                "Opens the live connection of a device as a stream of server-sent events that nudge the device to sync. The events, the limits and the problem types are described in docs/sync.md."
            )
            .DisableHttpMetrics();

        if (application.Configuration.GetValue<bool>("OpenApi:Enabled"))
        {
            application.MapOpenApi().AllowAnonymous();
        }
    }
}
