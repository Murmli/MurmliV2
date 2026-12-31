using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminRoleSteps
{
    public const string AdminsPath = "/v1/admin/accounts/admins";

    public const string RolePath = "/v1/admin/accounts/admin-role";

    public const string ChangesPath = "/v1/admin/accounts/admin-role-changes";

    public static async Task<IReadOnlyList<AdminAccountNameResponse>> ReadAdminsAsync(this SyncTestDevice device) =>
        (await device.SendAuthorizedAsync(HttpMethod.Get, AdminsPath).ReadBodyAsync<AdminAccountListResponse>()).Accounts;

    public static Task<HttpResponseMessage> GetAdminRoleAsync(this SyncTestDevice device, Guid accountId) =>
        device.PostAsync(RolePath, JsonContent.Create(new { accountId }));

    public static Task<AdminRoleResponse> ReadAdminRoleAsync(this SyncTestDevice device, Guid accountId) =>
        device.GetAdminRoleAsync(accountId).ReadBodyAsync<AdminRoleResponse>();

    public static Task<HttpResponseMessage> ChangeAdminRoleAsync(this SyncTestDevice device, Guid accountId, bool isGranted) =>
        device.PostAsync(ChangesPath, JsonContent.Create(new { accountId, isGranted }));
}
