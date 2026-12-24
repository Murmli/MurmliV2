using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class AccountStatusSteps
{
    public static readonly string[] DataTypes = [SyncTestDevice.AccountStatusDataType];

    private static readonly TimeSpan PollInterval = TimeSpan.FromSeconds(2);

    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(20);

    private static CancellationToken CancellationToken => TestContext.Current.CancellationToken;

    // Moves the clock on until the background service has handled every change
    public static Task HandleChangesAsync(ApiHost api) => WaitUntilAsync(api, async () => await CountOpenChangesAsync(api) == 0);

    // Moves the clock on in steps, by default in those of the background service
    public static async Task WaitUntilAsync(ApiHost api, Func<Task<bool>> condition, TimeSpan? step = null)
    {
        var start = Stopwatch.GetTimestamp();
        while (!await condition())
        {
            Assert.True(Stopwatch.GetElapsedTime(start) < Timeout, $"The condition did not hold within {Timeout.TotalSeconds} seconds.");
            api.TimeProvider.Advance(step ?? PollInterval);
            await Task.Delay(TimeSpan.FromMilliseconds(20), CancellationToken);
        }
    }

    public static Task<int> CountOpenChangesAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Set<CreditBalance>().CountAsync(balance => balance.AccessChangeId != null, CancellationToken));

    public static Task<AccountStatus?> ReadStatusAsync(ApiHost api, Guid accountId) =>
        api.QueryDatabaseAsync(context =>
            context
                .Set<AccountStatus>()
                .AsNoTracking()
                .SingleOrDefaultAsync(
                    status =>
                        context
                            .Set<SyncScope>()
                            .Any(scope => scope.Id == status.ScopeId && scope.OwnerAccountId == accountId && scope.Kind == SyncScope.PersonalKind),
                    CancellationToken
                )
        );

    public static async Task<(string? Reason, bool? IsRefundLocked)> ReadStoredReasonAsync(ApiHost api, Guid accountId)
    {
        var status = await ReadStatusAsync(api, accountId);
        return (status?.Reason, status?.IsRefundLocked);
    }

    public static async Task<string> SyncReasonAsync(SyncTestDevice device)
    {
        device.Token = null;
        var response = await device.SyncAsync(DataTypes, []);
        return Assert.Single(Assert.Single(response.Scopes).Records).Fields.GetProperty("reason").GetString()!;
    }
}
