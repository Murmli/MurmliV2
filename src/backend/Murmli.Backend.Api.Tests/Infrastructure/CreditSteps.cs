using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class CreditSteps
{
    public const string StartingCreditsExpiryOperationId = "starting-credits-expiry";

    private static readonly DateTimeOffset PeriodStart = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);

    private static readonly DateTimeOffset FarEnd = new(9000, 1, 1, 0, 0, 0, TimeSpan.Zero);

    public static async Task<int> GetBalanceAsync(ApiHost api, Guid accountId) =>
        (await UseLedgerAsync(api, ledger => ledger.GetOpenLotsAsync(accountId, TestContext.Current.CancellationToken))).Sum(lot => lot.Remaining);

    // Each name stands for a subscription of its own. Without a date its lot sorts behind all others that have one
    public static Task<bool> GrantAsync(ApiHost api, Guid accountId, string name, int amount, DateTimeOffset? expiresAt = null) =>
        ExecuteAsync(
            api,
            accountId,
            (balance, cancellationToken) =>
                balance.TryGrantQuotaAsync(GetSubscriptionId(accountId, name), PeriodStart, expiresAt ?? FarEnd, amount, cancellationToken)
        );

    // Tests name their orders, the ledger knows them by id
    public static Guid GetOrderId(Guid accountId, string orderName) => new(MD5.HashData(Encoding.UTF8.GetBytes($"{accountId}:{orderName}")));

    public static Task<CreditDebitResult> DebitAsync(ApiHost api, Guid accountId, string orderName, int amount, bool isStartable = true) =>
        UseLedgerAsync(
            api,
            ledger =>
                ledger.DebitAsync(
                    accountId,
                    GetOrderId(accountId, orderName),
                    CreditActionKind.RefineShoppingListItem,
                    amount,
                    _ => Task.FromResult(isStartable),
                    TestContext.Current.CancellationToken
                )
        );

    public static Task<CreditBookingResult> ReverseAsync(ApiHost api, Guid accountId, string orderName) =>
        UseLedgerAsync(api, ledger => ledger.ReverseAsync(GetOrderId(accountId, orderName), TestContext.Current.CancellationToken));

    public static Task<bool> RefundAsync(ApiHost api, Guid accountId, string name) =>
        ExecuteAsync(
            api,
            accountId,
            (balance, cancellationToken) => balance.ExpireRefundedAsync(GetSubscriptionId(accountId, name), PeriodStart, cancellationToken)
        );

    public static string GetGrantOperationId(Guid accountId, string name) => GetOperationId("quota", accountId, name);

    public static string GetRefundOperationId(Guid accountId, string name) => GetOperationId("store-refund", accountId, name);

    public static Task<bool> ExpireStartingCreditsAsync(ApiHost api, Guid accountId) =>
        ExecuteAsync(
            api,
            accountId,
            (balance, _) =>
            {
                balance.ExpireStartingCredits();
                return Task.CompletedTask;
            }
        );

    public static Task<bool> ExecuteAsync(ApiHost api, Guid accountId, Func<LockedCreditBalance, CancellationToken, Task> executeAsync) =>
        UseLedgerAsync(api, ledger => ledger.ExecuteAsync(accountId, executeAsync, TestContext.Current.CancellationToken));

    private static string GetSubscriptionId(Guid accountId, string name) => $"{accountId}:{name}";

    private static string GetOperationId(string operation, Guid accountId, string name) =>
        $"{operation}:{GetSubscriptionId(accountId, name)}:{PeriodStart.ToUnixTimeMilliseconds()}";

    private static async Task<T> UseLedgerAsync<T>(ApiHost api, Func<CreditLedger, Task<T>> use)
    {
        await using var scope = api.Services.CreateAsyncScope();
        return await use(scope.ServiceProvider.GetRequiredService<CreditLedger>());
    }
}
