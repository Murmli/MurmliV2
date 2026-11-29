using System.Net;
using System.Net.Http.Json;
using Murmli.Backend.Api.Sharing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class SharingRequests
{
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
}
