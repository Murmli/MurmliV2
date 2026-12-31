using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AiPauseSteps
{
    public const string PausePath = "/v1/admin/ai/pause";

    public const string ChangesPath = "/v1/admin/ai/pause-changes";

    public static Task<AiPauseResponse> ReadAiPauseAsync(this SyncTestDevice device) =>
        device.SendAuthorizedAsync(HttpMethod.Get, PausePath).ReadBodyAsync<AiPauseResponse>();

    public static Task<HttpResponseMessage> ChangeAiPauseAsync(this SyncTestDevice device, bool isPaused, string reason = "made-up reason") =>
        device.PostAsync(ChangesPath, JsonContent.Create(new { isPaused, reason }));
}
