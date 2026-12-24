using System.Net;
using System.Net.Http.Json;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Sharing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class SharedSubscriptionRequests
{
    public const string Path = "/v1/shared-subscription";

    public static Task<SharedSubscriptionStateResponse> ReadSharedSubscriptionAsync(this SyncTestDevice device) =>
        device.SendAuthorizedAsync(HttpMethod.Get, Path).ReadBodyAsync<SharedSubscriptionStateResponse>();

    public static Task<HttpResponseMessage> GetSharedSubscriptionOverviewAsync(this SyncTestDevice device) =>
        device.SendAuthorizedAsync(HttpMethod.Get, $"{Path}/overview");

    public static Task<SharedSubscriptionOverviewResponse> ReadSharedSubscriptionOverviewAsync(this SyncTestDevice device) =>
        device.GetSharedSubscriptionOverviewAsync().ReadBodyAsync<SharedSubscriptionOverviewResponse>();

    public static Task<HttpResponseMessage> InviteToSubscriptionAsync(this SyncTestDevice device) =>
        device.SendAuthorizedAsync(HttpMethod.Post, $"{Path}/invitations");

    public static Task<CreatedInvitationResponse> InviteToSubscriptionValidAsync(this SyncTestDevice device) =>
        device.InviteToSubscriptionAsync().ReadBodyAsync<CreatedInvitationResponse>();

    public static Task<HttpResponseMessage> RevokeSubscriptionInvitationAsync(this SyncTestDevice device, Guid invitationId) =>
        device.SendAuthorizedAsync(HttpMethod.Delete, $"{Path}/invitations/{invitationId}");

    public static async Task<HttpResponseMessage> PreviewSubscriptionAsync(this SyncTestDevice device, string? secret)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, $"{Path}/invitations/preview")
        {
            Content = JsonContent.Create(new InvitationSecretRequest(secret)),
        };
        return await device.SendAuthorizedAsync(request);
    }

    public static Task<SharedSubscriptionPreviewResponse> PreviewSubscriptionValidAsync(this SyncTestDevice device, string secret) =>
        device.PreviewSubscriptionAsync(secret).ReadBodyAsync<SharedSubscriptionPreviewResponse>();

    public static Task<HttpResponseMessage> RequestJoinAsync(this SyncTestDevice device, string? secret, Guid? operationId = null) =>
        device.RequestJoinAsync(new SharedSubscriptionJoinRequest(secret, true), (operationId ?? Guid.NewGuid()).ToString());

    public static async Task<HttpResponseMessage> RequestJoinAsync(
        this SyncTestDevice device,
        SharedSubscriptionJoinRequest body,
        string? operationIdHeader
    )
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, $"{Path}/joins") { Content = JsonContent.Create(body) };
        if (operationIdHeader is not null)
        {
            request.Headers.TryAddWithoutValidation(SharingRequests.OperationIdHeader, operationIdHeader);
        }

        return await device.SendAuthorizedAsync(request);
    }

    public static async Task<SharedSubscriptionOwnJoinResponse> RequestJoinValidAsync(this SyncTestDevice device, string secret) =>
        Assert.Single((await device.RequestJoinAsync(secret).ReadBodyAsync<SharedSubscriptionStateResponse>()).Joins);

    public static Task<HttpResponseMessage> WithdrawJoinAsync(this SyncTestDevice device, Guid joinId, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Post, $"{Path}/joins/{joinId}/withdraw", (operationId ?? Guid.NewGuid()).ToString());

    public static Task<HttpResponseMessage> ApproveJoinAsync(this SyncTestDevice device, Guid joinId, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Post, $"{Path}/joins/{joinId}/approve", (operationId ?? Guid.NewGuid()).ToString());

    public static Task<HttpResponseMessage> DeclineJoinAsync(this SyncTestDevice device, Guid joinId, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Post, $"{Path}/joins/{joinId}/decline", (operationId ?? Guid.NewGuid()).ToString());

    public static Task<HttpResponseMessage> RemoveSubscriptionMemberAsync(
        this SyncTestDevice device,
        Guid memberId,
        Guid? operationId = null,
        bool removesFromLists = false
    ) =>
        device.SendOperationAsync(
            HttpMethod.Delete,
            $"{Path}/members/{memberId}{(removesFromLists ? "?removeFromLists=true" : "")}",
            (operationId ?? Guid.NewGuid()).ToString()
        );

    public static Task<HttpResponseMessage> LeaveSubscriptionAsync(this SyncTestDevice device, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Post, $"{Path}/leave", (operationId ?? Guid.NewGuid()).ToString());

    public static Task<HttpResponseMessage> OfferListAsync(this SyncTestDevice device, Guid listId, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Put, GetOfferPath(listId), (operationId ?? Guid.NewGuid()).ToString());

    // The names of the recipients in alphabetical order, null when the answer does not name them
    public static async Task<IReadOnlyList<string>?> OfferListValidAsync(this SyncTestDevice device, Guid listId, Guid? operationId = null) =>
        (await device.OfferListAsync(listId, operationId).ReadBodyAsync<ScopeOfferingResponse>()).Recipients?.Select(recipient => recipient.Name).ToList();

    public static Task<HttpResponseMessage> AcceptOfferAsync(this SyncTestDevice device, Guid listId, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Post, $"{GetOfferPath(listId)}/accept", (operationId ?? Guid.NewGuid()).ToString());

    public static Task<HttpResponseMessage> DeclineOfferAsync(this SyncTestDevice device, Guid listId, Guid? operationId = null) =>
        device.SendOperationAsync(HttpMethod.Post, $"{GetOfferPath(listId)}/decline", (operationId ?? Guid.NewGuid()).ToString());

    public static string GetOfferPath(Guid listId) => $"/v1/scopes/{listId}/shared-subscription-offer";

    public static async Task SucceedAsync(this Task<HttpResponseMessage> sending)
    {
        using var response = await sending;
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
    }

    public static async Task FailAsync(this Task<HttpResponseMessage> sending, HttpStatusCode statusCode, string problemType)
    {
        using var response = await sending;
        await SyncTestDevice.AssertProblemAsync(response, statusCode, problemType);
    }

    public static async Task<T> ReadBodyAsync<T>(this Task<HttpResponseMessage> sending)
    {
        using var response = await sending;
        Assert.True(
            response.StatusCode == HttpStatusCode.OK,
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
        return Assert.IsType<T>(await response.Content.ReadFromJsonAsync<T>(TestContext.Current.CancellationToken));
    }
}
