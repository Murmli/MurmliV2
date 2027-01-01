using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminLockSteps
{
    public static async Task<IReadOnlyList<AdminAccountNameResponse>> ReadLockedAccountsAsync(this SyncTestDevice device, AdminLock adminLock) =>
        (await device.SendAuthorizedAsync(HttpMethod.Get, adminLock.ListPath).ReadBodyAsync<AdminAccountListResponse>()).Accounts;

    public static Task<HttpResponseMessage> GetLockAsync(this SyncTestDevice device, AdminLock adminLock, Guid accountId) =>
        device.PostAsync(adminLock.LockPath, JsonContent.Create(new { accountId }));

    public static Task<AdminLock.State> ReadLockAsync(this SyncTestDevice device, AdminLock adminLock, Guid accountId) =>
        device.GetLockAsync(adminLock, accountId).ReadBodyAsync<AdminLock.State>();

    public static Task<HttpResponseMessage> ChangeAiLockAsync(
        this SyncTestDevice device,
        Guid accountId,
        bool isLocked,
        string reason = "made-up reason"
    ) => device.ChangeLockAsync(AdminLock.Ai, accountId, isLocked, reason);

    public static Task<HttpResponseMessage> ChangeAccountLockAsync(
        this SyncTestDevice device,
        Guid accountId,
        bool isLocked,
        string reason = "made-up reason"
    ) => device.ChangeLockAsync(AdminLock.Account, accountId, isLocked, reason);

    public static Task<HttpResponseMessage> ChangeLockAsync(
        this SyncTestDevice device,
        AdminLock adminLock,
        Guid accountId,
        bool isLocked,
        string reason = "made-up reason"
    ) =>
        device.PostAsync(
            adminLock.ChangesPath,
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
