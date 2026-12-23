using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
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
        // WebApplication inserts authentication and authorization before the middleware registered here
        application.UseMiddleware<UserTelemetryMiddleware>();
        // Inside the UserId scope, otherwise unhandled exceptions are logged without it
        application.UseExceptionHandler();

        application.MapHealthChecks("/health").AllowAnonymous();

        var version1 = application.MapGroup("/v1");
        version1
            .MapGet("/users/me", UserEndpoints.GetMeAsync)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapDelete("/users/me", UserEndpoints.DeleteMeAsync)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPut("/users/me/display-name", UserEndpoints.SetDisplayNameAsync)
            .Produces<UserResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Sets or confirms the display name of the account. The rules for names, the daily limit of changes and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/users/me/purchases", SubscriptionEndpoints.ReportPurchaseAsync)
            .Produces<PurchaseReportResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status502BadGateway)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Makes the backend fetch the subscriptions of the account after a purchase or a restore. The limit and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/revenuecat/events", SubscriptionEndpoints.ReceiveEventAsync)
            .AllowAnonymous()
            .ExcludeFromDescription()
            .WithMetadata(new RequestSizeLimitAttribute(SubscriptionEndpoints.MaximumEventBytes))
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/invitations", SharingEndpoints.CreateInvitationAsync)
            .Produces<CreatedInvitationResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Creates an invitation link to a shared scope the account owns. The link, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapGet("/scopes/{scopeId}/invitations", SharingEndpoints.ListInvitationsAsync)
            .Produces<InvitationListResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Lists the valid invitations of a shared scope the account owns. The limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapDelete("/scopes/{scopeId}/invitations/{invitationId}", SharingEndpoints.RevokeInvitationAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Revokes an invitation of a shared scope the account owns, also one that is already ended or unknown. The limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/invitations/preview", SharingEndpoints.PreviewInvitationAsync)
            .Produces<InvitationPreviewResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Shows the shared scope an invitation leads to before joining. The secret, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/invitations/join", SharingEndpoints.JoinAsync)
            .Produces<JoinResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Joins the shared scope of an invitation. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapDelete("/scopes/{scopeId}/members/{memberId}", SharingEndpoints.RemoveMemberAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Removes a member from a shared scope the account owns and ends its open invitations. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/leave", SharingEndpoints.LeaveAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Leaves a shared scope the account is a member of but does not own. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/end-sharing", SharingEndpoints.EndSharingAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Removes every member from a shared scope the account owns and ends its open invitations. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPut("/scopes/{scopeId}/ownership-offer", SharingEndpoints.OfferOwnershipAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Offers the ownership of a shared scope the account owns to one of its members and replaces an open offer to another member. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapDelete("/scopes/{scopeId}/ownership-offer", SharingEndpoints.WithdrawOwnershipOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Withdraws the open ownership offer of a shared scope the account owns, also when there is none. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/ownership-offer/accept", SharingEndpoints.AcceptOwnershipOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Accepts the ownership offer the account holds in a shared scope: the account becomes the owner, the previous owner stays as a member and the open invitations end. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/ownership-offer/decline", SharingEndpoints.DeclineOwnershipOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Declines the ownership offer the account holds in a shared scope, also when there is none. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapGet("/shared-subscription", SharedSubscriptionEndpoints.GetStateAsync)
            .Produces<SharedSubscriptionStateResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Shows the role of the account in a shared subscription, what became of its own requests to join one and the lists offered to it. The limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapGet("/shared-subscription/overview", SharedSubscriptionEndpoints.GetOverviewAsync)
            .Produces<SharedSubscriptionOverviewResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Lists the valid invitations to the shared subscription the account pays, the joins waiting for its approval and its members. The limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/invitations", SharedSubscriptionEndpoints.CreateInvitationAsync)
            .Produces<CreatedInvitationResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Creates an invitation link to the subscription of the account, the first one opens the shared subscription. The link, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapDelete("/shared-subscription/invitations/{invitationId}", SharedSubscriptionEndpoints.RevokeInvitationAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Revokes an invitation to the shared subscription, also one that has already ended or is unknown. The limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/invitations/preview", SharedSubscriptionEndpoints.PreviewInvitationAsync)
            .Produces<SharedSubscriptionPreviewResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Shows the shared subscription an invitation leads to, or why the account cannot join it. The secret, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/joins", SharedSubscriptionEndpoints.RequestJoinAsync)
            .Produces<SharedSubscriptionStateResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Asks to join the shared subscription of an invitation, which its payer has to approve. The consent, the operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/joins/{joinId}/withdraw", SharedSubscriptionEndpoints.WithdrawJoinAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Withdraws a waiting join of the account. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/joins/{joinId}/approve", SharedSubscriptionEndpoints.ApproveJoinAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Approves a waiting join and makes its account a member of the shared subscription. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/joins/{joinId}/decline", SharedSubscriptionEndpoints.DeclineJoinAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Declines a waiting join. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapDelete("/shared-subscription/members/{memberId}", SharedSubscriptionEndpoints.RemoveMemberAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Removes a member from the shared subscription of the account, with removeFromLists also from every shared scope the account owns. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/shared-subscription/leave", SharedSubscriptionEndpoints.LeaveAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Leaves the shared subscription of the account, which dissolves it if the account is its payer. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPut("/scopes/{scopeId}/shared-subscription-offer", SharedSubscriptionEndpoints.OfferScopeAsync)
            .Produces<ScopeOfferingResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Offers a shared scope the account owns to every person of its shared subscription who is not in it, and replaces earlier offers of the scope. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/shared-subscription-offer/accept", SharedSubscriptionEndpoints.AcceptScopeOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Accepts the offer of a shared scope and joins it. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapPost("/scopes/{scopeId}/shared-subscription-offer/decline", SharedSubscriptionEndpoints.DeclineScopeOfferAsync)
            .Produces(StatusCodes.Status204NoContent)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status429TooManyRequests)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Declines the offer of a shared scope. The operation ID, the rules for retries, the limits and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapGet("/credits", CreditEndpoints.GetCreditsAsync)
            .Produces<CreditsResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Returns the credit balance the account pays from with its origin, its lots, the quota of the running subscription period and the price per kind of action. The values and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
        version1
            .MapGet("/credits/bookings", CreditEndpoints.ListBookingsAsync)
            .Produces<CreditBookingListResponse>(StatusCodes.Status200OK)
            .ProducesProblem(StatusCodes.Status400BadRequest)
            .ProducesProblem(StatusCodes.Status410Gone)
            .ProducesProblem(StatusCodes.Status503ServiceUnavailable)
            .WithDescription(
                "Lists the bookings of the credit balance page by page, the newest first. The values, the cursor and the problem types are described in docs/api.md."
            )
            .AddEndpointFilter<DatabaseDisturbanceFilter>();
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
