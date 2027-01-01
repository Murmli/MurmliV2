using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminChangeLogSteps
{
    public const string LogPath = "/v1/admin/change-log";

    public const string AuthorsPath = "/v1/admin/change-log/authors";

    public static Task<HttpResponseMessage> GetChangeLogAsync(
        this SyncTestDevice device,
        string? area = null,
        Guid? changedByAccountId = null,
        string? cursor = null
    ) =>
        device.PostAsync(
            LogPath,
            JsonContent.Create(
                new
                {
                    area,
                    changedByAccountId,
                    cursor,
                }
            )
        );

    public static Task<AdminChangeLogResponse> ReadChangeLogAsync(
        this SyncTestDevice device,
        string? area = null,
        Guid? changedByAccountId = null,
        string? cursor = null
    ) => device.GetChangeLogAsync(area, changedByAccountId, cursor).ReadBodyAsync<AdminChangeLogResponse>();

    public static async Task<IReadOnlyList<AdminAccountNameResponse>> ReadChangeLogAuthorsAsync(this SyncTestDevice device) =>
        (await device.SendAuthorizedAsync(HttpMethod.Get, AuthorsPath).ReadBodyAsync<AdminAccountListResponse>()).Accounts;
}
