using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class CreditSteps
{
    public const string RefundOperationId = $"store-refund:{RefundedSubscriptionId}:0";

    public const string StartingCreditsExpiryOperationId = "starting-credits-expiry";

    private const string RefundedSubscriptionId = "refunded-subscription";

    public static async Task<int> GetBalanceAsync(ApiHost api, Guid accountId) =>
        (await UseLedgerAsync(api, ledger => ledger.GetOpenLotsAsync(accountId, TestContext.Current.CancellationToken))).Sum(lot => lot.Remaining);

    public static Task<CreditBookingResult> GrantAsync(
        ApiHost api,
        Guid accountId,
        string operationId,
        int amount,
        DateTimeOffset? expiresAt = null,
        CreditBookingKind? kind = null
    ) =>
        UseLedgerAsync(
            api,
            ledger =>
                ledger.GrantAsync(accountId, operationId, kind ?? CreditBookingKind.Quota, amount, expiresAt, TestContext.Current.CancellationToken)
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

    // Every lot of the account counts as one of the refunded subscription
    public static async Task RefundAsync(ApiHost api, Guid accountId)
    {
        await new DatabaseAdministration(api.ConnectionString).SetLotSubscriptionAsync(accountId, RefundedSubscriptionId);
        await ExecuteAsync(
            api,
            accountId,
            (balance, cancellationToken) => balance.ExpireRefundedAsync(RefundedSubscriptionId, DateTimeOffset.UnixEpoch, cancellationToken)
        );
    }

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

    private static async Task<T> UseLedgerAsync<T>(ApiHost api, Func<CreditLedger, Task<T>> use)
    {
        await using var scope = api.Services.CreateAsyncScope();
        return await use(scope.ServiceProvider.GetRequiredService<CreditLedger>());
    }
}
