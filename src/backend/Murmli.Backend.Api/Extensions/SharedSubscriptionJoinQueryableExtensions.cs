using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Extensions;

internal static class SharedSubscriptionJoinQueryableExtensions
{
    public static IQueryable<SharedSubscriptionJoin> WhereOpen(this IQueryable<SharedSubscriptionJoin> joins, DateTimeOffset now) =>
        joins.Where(join =>
            // Without its shared subscription the join has expired
            join.SharedSubscriptionId != null
            && join.State == SharedSubscriptionJoinState.Waiting
            && join.EndsAt > now
        );
}
