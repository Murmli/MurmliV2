using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.Extensions.Logging;

namespace Murmli.Backend.Api.AuthService;

internal sealed partial class AuthServiceClient(HttpClient httpClient, ILogger<AuthServiceClient> logger)
{
    public async Task<UserDeletionResult> TryDeleteUserAsync(string authUserId, CancellationToken cancellationToken = default)
    {
        try
        {
            using var response = await httpClient.PostAsJsonAsync("service/delete-user", new DeleteUserRequest(authUserId), cancellationToken);
            if (response.IsSuccessStatusCode)
            {
                return ReportsFailedAppleRevocation(await response.Content.ReadAsByteArrayAsync(cancellationToken))
                    ? UserDeletionResult.DeletedWithoutAppleRevocation
                    : UserDeletionResult.Deleted;
            }

            LogUserDeletionFailed((int)response.StatusCode);
            return UserDeletionResult.Failed;
        }
        catch (HttpRequestException exception)
        {
            LogUserDeletionFailed(null, exception);
            return UserDeletionResult.Failed;
        }
        catch (TaskCanceledException exception) when (!cancellationToken.IsCancellationRequested)
        {
            LogUserDeletionFailed(null, exception);
            return UserDeletionResult.Failed;
        }
    }

    // The user is already deleted, so a body that cannot be read must not fail the deletion
    private static bool ReportsFailedAppleRevocation(byte[] body)
    {
        if (body.Length == 0)
        {
            return false;
        }

        try
        {
            return JsonSerializer.Deserialize<DeleteUserResponse>(body, JsonSerializerOptions.Web) is { AppleRevocationFailed: true };
        }
        catch (JsonException)
        {
            return false;
        }
    }
}
