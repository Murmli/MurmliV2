using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.Logging;

namespace Murmli.Backend.Api.AuthService;

internal sealed partial class AuthServiceClient(HttpClient httpClient, ILogger<AuthServiceClient> logger)
{
    public async Task<bool> TryDeleteUserAsync(string authUserId, CancellationToken cancellationToken = default)
    {
        try
        {
            using var response = await httpClient.PostAsJsonAsync("service/delete-user", new DeleteUserRequest(authUserId), cancellationToken);
            if (response.IsSuccessStatusCode)
            {
                return true;
            }

            LogUserDeletionFailed((int)response.StatusCode);
            return false;
        }
        catch (HttpRequestException exception)
        {
            LogUserDeletionFailed(null, exception);
            return false;
        }
        catch (TaskCanceledException exception) when (!cancellationToken.IsCancellationRequested)
        {
            LogUserDeletionFailed(null, exception);
            return false;
        }
    }

    public async Task<AppleNotificationResult> ProcessAppleNotificationAsync(string payload, CancellationToken cancellationToken = default)
    {
        try
        {
            using var response = await httpClient.PostAsJsonAsync(
                "service/apple-notification",
                new AppleNotificationRequest(payload),
                cancellationToken
            );
            switch (response.StatusCode)
            {
                case HttpStatusCode.OK:
                    var notification = await response.Content.ReadFromJsonAsync<AppleNotificationResponse>(cancellationToken);
                    return new AppleNotificationResult(AppleNotificationStatus.Processed, notification?.UserToDelete);
                case HttpStatusCode.BadRequest:
                    return new AppleNotificationResult(AppleNotificationStatus.Rejected);
                default:
                    LogAppleNotificationFailed((int)response.StatusCode);
                    return new AppleNotificationResult(AppleNotificationStatus.Failed);
            }
        }
        catch (HttpRequestException exception)
        {
            LogAppleNotificationFailed(null, exception);
            return new AppleNotificationResult(AppleNotificationStatus.Failed);
        }
        catch (TaskCanceledException exception) when (!cancellationToken.IsCancellationRequested)
        {
            LogAppleNotificationFailed(null, exception);
            return new AppleNotificationResult(AppleNotificationStatus.Failed);
        }
    }
}
