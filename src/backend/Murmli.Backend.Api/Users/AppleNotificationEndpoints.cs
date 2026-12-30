using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.AuthService;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Users;

internal static class AppleNotificationEndpoints
{
    public const int MaximumNotificationBytes = 16 * 1024;

    public static async Task<IResult> ReceiveAsync(
        HttpRequest request,
        [FromServices] IOptions<Microsoft.AspNetCore.Http.Json.JsonOptions> jsonOptions,
        [FromServices] AuthServiceClient authServiceClient,
        [FromServices] UserRegistry userRegistry
    )
    {
        AppleNotificationRequest? notification;
        try
        {
            // Apple does not document its Content-Type, binding the body would answer 415 to any but JSON
            notification = await JsonSerializer.DeserializeAsync<AppleNotificationRequest>(
                request.Body,
                jsonOptions.Value.SerializerOptions,
                request.HttpContext.RequestAborted
            );
        }
        catch (JsonException)
        {
            return CommonProblems.InvalidRequest();
        }
        catch (BadHttpRequestException exception)
        {
            return TypedResults.StatusCode(exception.StatusCode);
        }

        if (string.IsNullOrEmpty(notification?.Payload))
        {
            return CommonProblems.InvalidRequest();
        }

        // Apple documents no second delivery, a started notification must run to the end even if the connection closes
        var result = await authServiceClient.ProcessAppleNotificationAsync(notification.Payload, CancellationToken.None);
        if (result.Status == AppleNotificationStatus.Rejected)
        {
            return CommonProblems.InvalidRequest();
        }

        var isCompleted =
            result.Status == AppleNotificationStatus.Processed
            && (result.UserToDelete is null || await userRegistry.DeleteAsync(result.UserToDelete, CancellationToken.None));
        return isCompleted ? TypedResults.Ok() : TypedResults.Problem(statusCode: StatusCodes.Status502BadGateway);
    }
}
