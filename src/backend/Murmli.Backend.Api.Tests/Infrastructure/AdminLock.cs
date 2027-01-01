using Murmli.Backend.Api.Admin;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed record AdminLock(string ListPath, string LockPath, string ChangesPath, string ChangesTable, string ChangedProblemType)
{
    public static readonly AdminLock Ai = new(
        "/v1/admin/accounts/ai-locked",
        "/v1/admin/accounts/ai-lock",
        "/v1/admin/accounts/ai-lock-changes",
        "identity.ai_lock_changes",
        TestProblemTypes.AiLockChanged
    );

    public static readonly AdminLock Account = new(
        "/v1/admin/accounts/locked",
        "/v1/admin/accounts/lock",
        "/v1/admin/accounts/lock-changes",
        "identity.account_lock_changes",
        TestProblemTypes.AccountLockChanged
    );

    // What the answers about both locks have in common
    public sealed record State(bool IsLocked, IReadOnlyList<AdminLockChangeResponse> Changes);
}
