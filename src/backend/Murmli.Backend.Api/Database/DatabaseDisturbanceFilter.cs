using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Problems;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Api.Database;

internal sealed partial class DatabaseDisturbanceFilter(IOptions<DatabaseOptions> databaseOptions, ILogger<DatabaseDisturbanceFilter> logger)
    : IEndpointFilter
{
    public async ValueTask<object?> InvokeAsync(EndpointFilterInvocationContext context, EndpointFilterDelegate next)
    {
        try
        {
            return await next(context);
        }
        catch (Exception exception) when (exception.IsDatabaseDisturbance())
        {
            LogDatabaseUnavailable(exception);
            return new ServiceUnavailableProblem(databaseOptions.Value.UnavailableRetryAfter);
        }
    }
}
