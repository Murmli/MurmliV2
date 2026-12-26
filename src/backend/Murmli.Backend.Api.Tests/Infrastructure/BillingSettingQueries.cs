using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class BillingSettingQueries
{
    public static Task<string?> FindValueAsync(ApiHost api, string name) =>
        api.QueryDatabaseAsync(context =>
            context
                .Set<BillingSettingEntry>()
                .Where(entry => entry.Name == name)
                .Select(entry => entry.Value)
                .SingleOrDefaultAsync(TestContext.Current.CancellationToken)
        );

    public static Task<List<BillingSettingChange>> ReadChangesAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Set<BillingSettingChange>().AsNoTracking().ToListAsync(TestContext.Current.CancellationToken));
}
