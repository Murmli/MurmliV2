using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;

namespace Murmli.Backend.Api.Admin;

internal static class AdminEndpoints
{
    // AdminAccessMiddleware has already refused every account without access
    public static NoContent GetAccess() => TypedResults.NoContent();
}
