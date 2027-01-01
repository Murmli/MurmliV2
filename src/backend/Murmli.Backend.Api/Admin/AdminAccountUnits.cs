using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccountUnits(MurmliDbContext context, DatabaseUnits units)
{
    // The callback may run again, with the same ID for its entry in the log. After the ID it gets the author and the account, the account as null
    // if it does not exist or its deletion has begun
    public async Task<AdminAccountChangeResult> ChangeAsync<TChange>(
        Guid accountId,
        Guid authorAccountId,
        Func<Guid, User, User?, CancellationToken, Task<AdminAccountChangeResult>> changeAsync,
        CancellationToken cancellationToken = default
    )
        where TChange : AccountChange
    {
        if (accountId == authorAccountId)
        {
            return AdminAccountChangeResult.OwnAccount;
        }

        var changeId = Guid.NewGuid();
        return await units.ExecuteAsync(
            async attemptCancellationToken =>
            {
                // In the order of the IDs, otherwise two accounts that change each other wait for each other.
                // A LINQ operator after FromSql would wrap the lock in a subquery
                var accounts = await context
                    .Users.FromSql(
                        $"SELECT * FROM identity.users WHERE id IN ({authorAccountId}, {accountId}) AND deletion_started_at IS NULL ORDER BY id FOR NO KEY UPDATE"
                    )
                    .AsTracking()
                    .ToListAsync(attemptCancellationToken);
                return accounts.SingleOrDefault(user => user.Id == authorAccountId) is { } author
                    ? await changeAsync(changeId, author, accounts.SingleOrDefault(user => user.Id == accountId), attemptCancellationToken)
                    : AdminAccountChangeResult.AuthorGone;
            },
            // A replay after an ambiguous commit would take its own change for that of someone else
            verifyCancellationToken => context.Set<TChange>().AnyAsync(change => change.Id == changeId, verifyCancellationToken),
            cancellationToken
        );
    }
}
