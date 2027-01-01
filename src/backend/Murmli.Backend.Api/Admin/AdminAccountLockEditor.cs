using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccountLockEditor(MurmliDbContext context, AdminAccountUnits units, CreditLedger creditLedger, TimeProvider timeProvider)
{
    // Null for an account that does not exist or whose deletion has begun
    public Task<AdminAccountLockResponse?> FindAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var changes = context.GetLockChanges<AccountLockChange>(accountId);
        return context
            .Users.Where(user => user.Id == accountId && user.DeletionStartedAt == null)
            .Select(user => new AdminAccountLockResponse(user.IsLocked, user.Roles.Contains(UserRole.Admin), changes.ToList()))
            .SingleOrDefaultAsync(cancellationToken);
    }

    public Task<AdminAccountChangeResult> ChangeAsync(
        Guid accountId,
        bool isLocked,
        string reason,
        Guid authorAccountId,
        CancellationToken cancellationToken = default
    )
    {
        var changeId = Guid.NewGuid();
        return units.ChangeAsync<AccountLockChange>(
            accountId,
            authorAccountId,
            change => change.Id == changeId,
            async (_, account, attemptCancellationToken) =>
            {
                if (account is null)
                {
                    return AdminAccountChangeResult.AccountMissing;
                }

                if (account.IsLocked == isLocked)
                {
                    return AdminAccountChangeResult.Conflict;
                }

                if (isLocked && account.Roles.Contains(UserRole.Admin))
                {
                    return AdminAccountChangeResult.AccountHasAdminRole;
                }

                var now = timeProvider.GetUtcNow();
                account.IsLocked = isLocked;
                // Lifting sets it as well, otherwise what arrived during the lock would be caught up
                account.AiExcludedUntil = now;
                context.Add(
                    new AccountLockChange
                    {
                        Id = changeId,
                        AccountId = accountId,
                        IsLocked = isLocked,
                        Reason = reason,
                        ChangedAt = now,
                        AuthorAccountId = authorAccountId,
                    }
                );
                await context.SaveChangesAsync(attemptCancellationToken);
                await creditLedger.MarkAccessChangedAsync([accountId], attemptCancellationToken);
                return AdminAccountChangeResult.Stored;
            },
            cancellationToken
        );
    }
}
