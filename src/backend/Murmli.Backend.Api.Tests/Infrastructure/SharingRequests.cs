using System.Net;
using System.Net.Http.Json;
using Murmli.Backend.Api.Sharing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class SharingRequests
{
    private const string OperationIdHeader = "Murmli-Operation-Id";

    public static string GetSecret(this CreatedInvitationResponse invitation) => invitation.Link[(invitation.Link.IndexOf('#') + 1)..];

    public static Task<HttpResponseMessage> CreateInvitationAsync(this SyncTestDevice device, Guid scopeId) =>
        device.SendAuthorizedAsync(HttpMethod.Post, $"/v1/scopes/{scopeId}/invitations");

    public static async Task<CreatedInvitationResponse> CreateValidInvitationAsync(this SyncTestDevice device, Guid scopeId)
    {
        using var response = await device.CreateInvitationAsync(scopeId);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var invitation = await response.Content.ReadFromJsonAsync<CreatedInvitationResponse>(TestContext.Current.CancellationToken);
        return Assert.IsType<CreatedInvitationResponse>(invitation);
    }

    public static Task<HttpResponseMessage> ListInvitationsAsync(this SyncTestDevice device, Guid scopeId) =>
        device.SendAuthorizedAsync(HttpMethod.Get, $"/v1/scopes/{scopeId}/invitations");

    public static Task<HttpResponseMessage> RevokeInvitationAsync(this SyncTestDevice device, Guid scopeId, Guid invitationId) =>
        device.SendAuthorizedAsync(HttpMethod.Delete, $"/v1/scopes/{scopeId}/invitations/{invitationId}");

    public static async Task<HttpResponseMessage> PreviewInvitationAsync(this SyncTestDevice device, string? secret)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/invitations/preview")
        {
            Content = JsonContent.Create(new InvitationSecretRequest(secret)),
        };
        return await device.SendAuthorizedAsync(request);
    }

    public static async Task<InvitationPreviewResponse> PreviewValidInvitationAsync(this SyncTestDevice device, string secret)
    {
        using var response = await device.PreviewInvitationAsync(secret);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var preview = await response.Content.ReadFromJsonAsync<InvitationPreviewResponse>(TestContext.Current.CancellationToken);
        return Assert.IsType<InvitationPreviewResponse>(preview);
    }

    public static Task<HttpResponseMessage> JoinAsync(this SyncTestDevice device, string? secret, Guid? operationId = null) =>
        device.JoinWithOperationIdHeaderAsync(secret, (operationId ?? Guid.NewGuid()).ToString());

    public static async Task<HttpResponseMessage> JoinWithOperationIdHeaderAsync(this SyncTestDevice device, string? secret, string? operationIdHeader)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/invitations/join")
        {
            Content = JsonContent.Create(new InvitationSecretRequest(secret)),
        };
        if (operationIdHeader is not null)
        {
            request.Headers.TryAddWithoutValidation(OperationIdHeader, operationIdHeader);
        }

        return await device.SendAuthorizedAsync(request);
    }

    public static async Task<Guid> JoinValidAsync(this SyncTestDevice device, string secret, Guid? operationId = null)
    {
        using var response = await device.JoinAsync(secret, operationId);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var joined = await response.Content.ReadFromJsonAsync<JoinResponse>(TestContext.Current.CancellationToken);
        return Assert.IsType<JoinResponse>(joined).ScopeId;
    }
}
