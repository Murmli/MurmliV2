using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Cleanup;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class SharedSubscriptionSteps
{
    public const string ProductId = "prodtest";

    public static Task<ApiHost> StartAsync(
        string connectionString,
        string changedDefaults = "{}",
        Dictionary<string, string?>? configuration = null,
        IInterceptor? interceptor = null
    ) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>(configuration ?? []) { ["Billing:Defaults"] = BillingDefaultsJson.With(changedDefaults) },
            interceptor: interceptor,
            usesRealAccountAccess: true
        );

    // The service that rewrites the status runs, and credits that are used up have no tolerance
    public static Task<ApiHost> StartWithAccountStatusAsync(string connectionString, ICollection<LogRecord>? logRecords = null) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>
            {
                ["AccountStatus:BackgroundEnabled"] = "true",
                ["Billing:Defaults"] = BillingDefaultsJson.With("""{"DepletionTolerance":"00:00:00"}"""),
            },
            logRecords: logRecords,
            usesRealAccountAccess: true
        );

    public static async Task<SyncTestDevice> SignInPayerAsync(ApiHost api, double endDay = 30)
    {
        var payer = await SyncTestDevice.SignInAsync(api);
        await SubscribeAsync(api, payer, endDay);
        return payer;
    }

    // Without credits its status shows nothing but what comes from the shared subscription
    public static async Task<SyncTestDevice> SignInWithoutCreditsAsync(ApiHost api)
    {
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
        return device;
    }

    public static async Task<(SyncTestDevice Payer, SyncTestDevice[] Members)> SignInSharedAsync(ApiHost api, int memberCount)
    {
        var payer = await SignInPayerAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var members = new SyncTestDevice[memberCount];
        for (var index = 0; index < memberCount; index++)
        {
            members[index] = await SyncTestDevice.SignInAsync(api);
            await AddMemberAsync(payer, members[index], secret);
        }

        return (payer, members);
    }

    public static async Task SubscribeAsync(
        ApiHost api,
        SyncTestDevice device,
        double endDay = 30,
        string productId = ProductId,
        double startDay = 0
    )
    {
        var subscription = RevenueCatSteps.CreateSubscription(GetSubscriptionId(device), startDay, endDay);
        subscription["product_id"] = productId;
        api.RevenueCat.SetSubscriptions(device.AccountId, subscription);
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
    }

    // Before the end of the period this is a refund
    public static async Task EndSubscriptionAsync(ApiHost api, SyncTestDevice device, double endDay = 30)
    {
        api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateExpiredSubscription(GetSubscriptionId(device), 0, endDay));
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
    }

    public static async Task RenewSubscriptionAsync(ApiHost api, SyncTestDevice device)
    {
        api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription($"renewed-{device.AccountId}", 2, 40));
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
    }

    // Only before a membership: during it the payer would pay
    public static async Task SubscribeAndUseCreditsAsync(ApiHost api, SyncTestDevice device)
    {
        await SubscribeAsync(api, device);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", 1);
    }

    public static async Task LockAfterRefundAsync(ApiHost api, SyncTestDevice device)
    {
        await SubscribeAndUseCreditsAsync(api, device);
        await EndSubscriptionAsync(api, device);
        Assert.True(await RevenueCatSteps.IsLockedAsync(api, device.AccountId));
    }

    public static async Task<Guid> AddMemberAsync(SyncTestDevice payer, SyncTestDevice member, string? secret = null)
    {
        var state = await member
            .RequestJoinAsync(secret ?? (await payer.InviteToSubscriptionValidAsync()).GetSecret())
            .ReadBodyAsync<SharedSubscriptionStateResponse>();
        var before = await payer.ReadSharedSubscriptionOverviewAsync();
        var join = Assert.Single(before.Joins, waiting => state.Joins.Any(own => own.JoinId == waiting.JoinId));
        await payer.ApproveJoinAsync(join.JoinId).SucceedAsync();
        var after = await payer.ReadSharedSubscriptionOverviewAsync();
        return Assert.Single(after.Members, person => before.Members.All(known => known.MemberId != person.MemberId)).MemberId;
    }

    public static async Task<Guid> CreateListAsync(ApiHost api, SyncTestDevice owner, string name = "list")
    {
        var listId = Guid.NewGuid();
        var response = await owner.SyncShoppingAsync(owner.CreateList(listId, api.TimeProvider.GetUtcNow(), name));
        Assert.Null(Assert.Single(response.Results).Reason);
        return listId;
    }

    public static async Task<bool> IsInListAsync(ApiHost api, SyncTestDevice device, Guid listId) =>
        (await SharedScopeQueries.ReadMemberEntriesAsync(api, listId)).Any(entry =>
            entry.AccountId == device.AccountId && entry.State == SyncMemberState.Active
        );

    public static Task RunCleanupAsync(ApiHost api) =>
        api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

    public static Task<int> CountAsync<TEntity>(ApiHost api)
        where TEntity : class => api.QueryDatabaseAsync(context => context.Set<TEntity>().CountAsync(TestContext.Current.CancellationToken));

    public static string GetSubscriptionId(SyncTestDevice device) => $"sub-{device.AccountId}";
}
