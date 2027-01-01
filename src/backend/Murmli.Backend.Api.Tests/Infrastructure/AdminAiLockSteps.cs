using System.Net.Http.Json;
using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AdminAiLockSteps
{
    public const string AiLockedPath = "/v1/admin/accounts/ai-locked";

    public const string LockPath = "/v1/admin/accounts/ai-lock";

    public const string ChangesPath = "/v1/admin/accounts/ai-lock-changes";

    public static async Task<IReadOnlyList<AdminAccountNameResponse>> ReadAiLockedAsync(this SyncTestDevice device) =>
        (await device.SendAuthorizedAsync(HttpMethod.Get, AiLockedPath).ReadBodyAsync<AdminAccountListResponse>()).Accounts;

    public static Task<HttpResponseMessage> GetAiLockAsync(this SyncTestDevice device, Guid accountId) =>
        device.PostAsync(LockPath, JsonContent.Create(new { accountId }));

    public static Task<AdminAiLockResponse> ReadAiLockAsync(this SyncTestDevice device, Guid accountId) =>
        device.GetAiLockAsync(accountId).ReadBodyAsync<AdminAiLockResponse>();

    public static Task<HttpResponseMessage> ChangeAiLockAsync(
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
