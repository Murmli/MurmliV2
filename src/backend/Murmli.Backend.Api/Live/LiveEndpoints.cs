using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Api.Sync;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.Live;

internal static class LiveEndpoints
{
    public static IResult Connect(
        HttpContext httpContext,
        [FromHeader(Name = SyncEndpoints.DeviceIdHeader)] string? deviceId,
        [FromServices] LiveConnectionRegistry registry,
        [FromServices] SyncRateLimiter rateLimiter,
        [FromServices] ApiTelemetry telemetry,
        [FromServices] IOptions<SyncOptions> syncOptions,
        [FromServices] IHostApplicationLifetime lifetime
    )
    {
        if (httpContext.Features.Get<AccountFeature>() is not { IsBeingDeleted: false } account)
        {
            return Rejected(telemetry, LiveConnectionRejection.AccountGone, Problem(StatusCodes.Status410Gone, ProblemTypes.AccountGone));
        }

        if (!Guid.TryParseExact(deviceId, "D", out var device) || device.Version != 4)
        {
            return Rejected(telemetry, LiveConnectionRejection.InvalidRequest, Problem(StatusCodes.Status400BadRequest, ProblemTypes.InvalidRequest));
        }

        httpContext.Features.Get<IHttpActivityFeature>()?.Activity.SetTag(LogProperties.DeviceId, device.ToString());
        if (!rateLimiter.TryAcquireLiveConnection(account.AccountId, device, out var retryAfter))
        {
            return Rejected(telemetry, LiveConnectionRejection.RateLimited, new RateLimitedProblem(retryAfter));
        }

        var options = syncOptions.Value.Live;
        if (registry.TryRegister(account.AccountId, device, out var connection, out var rejection))
        {
            return new LiveStreamResult(connection, registry, telemetry, options, lifetime.ApplicationStopping);
        }

        return rejection == LiveConnectionRejection.AccountGone
            ? Rejected(telemetry, rejection, Problem(StatusCodes.Status410Gone, ProblemTypes.AccountGone))
            : Rejected(telemetry, rejection, new RateLimitedProblem(options.ConnectionLimitRetryAfter));
    }

    private static IResult Rejected(ApiTelemetry telemetry, string rejection, IResult result)
    {
        telemetry.RecordLiveConnectionRejected(rejection);
        return result;
    }

    private static ProblemHttpResult Problem(int statusCode, string type) => TypedResults.Problem(statusCode: statusCode, type: type);
}
