using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminAccountLockSteps
{
    public const string LockedPath = "/v1/admin/accounts/locked";

    public const string LockPath = "/v1/admin/accounts/lock";

    public const string ChangesPath = "/v1/admin/accounts/lock-changes";

    public static async Task<IReadOnlyList<AdminAccountNameResponse>> ReadLockedAccountsAsync(this SyncTestDevice device) =>
        (await device.SendAuthorizedAsync(HttpMethod.Get, LockedPath).ReadBodyAsync<AdminAccountListResponse>()).Accounts;

    public static Task<HttpResponseMessage> GetAccountLockAsync(this SyncTestDevice device, Guid accountId) =>
        device.PostAsync(LockPath, JsonContent.Create(new { accountId }));

    public static Task<AdminAccountLockResponse> ReadAccountLockAsync(this SyncTestDevice device, Guid accountId) =>
        device.GetAccountLockAsync(accountId).ReadBodyAsync<AdminAccountLockResponse>();

    public static Task<HttpResponseMessage> ChangeAccountLockAsync(
        this SyncTestDevice device,
        Guid accountId,
        bool isLocked,
        string reason = "made-up reason"
    ) =>
        device.PostAsync(
            ChangesPath,
            JsonContent.Create(
                new
                {
                    accountId,
                    isLocked,
                    reason,
                }
            )
        );
}
