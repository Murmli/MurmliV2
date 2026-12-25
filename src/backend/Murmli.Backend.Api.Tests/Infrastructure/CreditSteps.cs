using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class CreditSteps
{
    public const string StartingCreditsExpiryOperationId = "starting-credits-expiry";

    private static readonly DateTimeOffset PeriodStart = ApiHost.ClockStart;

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

    // Tests name their corrections as well. Without an author the account corrects itself
    public static Task<CreditCorrectionResult> CorrectAsync(
        ApiHost api,
        Guid accountId,
        string name,
        int amount,
        string reason = "made-up reason",
        Guid? authorAccountId = null
    ) =>
        UseLedgerAsync(
            api,
            ledger =>
                ledger.CorrectAsync(
                    accountId,
                    GetOrderId(accountId, name),
                    amount,
                    reason,
                    authorAccountId ?? accountId,
                    TestContext.Current.CancellationToken
                )
        );

    public static Task<List<CreditCorrectionEntry>> GetCorrectionsAsync(ApiHost api, Guid accountId) =>
        UseLedgerAsync(api, ledger => ledger.GetCorrectionsAsync(accountId, TestContext.Current.CancellationToken));

    public static async Task<IEnumerable<CreditBalanceState>> GetBalancesAsync(ApiHost api, params Guid[] accountIds) =>
        (await UseLedgerAsync(api, ledger => ledger.GetBalancesAsync(accountIds, TestContext.Current.CancellationToken))).OrderBy(balance =>
            accountIds.IndexOf(balance.AccountId)
        );

    public static string GetCorrectionOperationId(Guid accountId, string name) => $"correction:{GetOrderId(accountId, name)}";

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
