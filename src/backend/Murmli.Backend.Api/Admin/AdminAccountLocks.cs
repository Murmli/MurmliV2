using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal static class AdminAccountLocks
{
    // In the order of the IDs, otherwise two accounts that change each other wait for each other.
    // A LINQ operator after FromSql would wrap the lock in a subquery
    public static Task<List<User>> LockActiveAccountsAsync(
        this MurmliDbContext context,
        Guid authorAccountId,
        Guid accountId,
        CancellationToken cancellationToken = default
    ) =>
        context
            .Users.FromSql(
                $"SELECT * FROM identity.users WHERE id IN ({authorAccountId}, {accountId}) AND deletion_started_at IS NULL ORDER BY id FOR NO KEY UPDATE"
            )
            .AsTracking()
            .ToListAsync(cancellationToken);
}
