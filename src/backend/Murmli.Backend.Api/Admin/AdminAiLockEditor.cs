using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAiLockEditor(MurmliDbContext context, AdminAccountUnits units, CreditLedger creditLedger, TimeProvider timeProvider)
{
    // Null for an account that does not exist or whose deletion has begun
    public Task<AdminAiLockResponse?> FindAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var changes = context.GetLockChanges<AiLockChange>(accountId);
        return context
            .Users.Where(user => user.Id == accountId && user.DeletionStartedAt == null)
            .Select(user => new AdminAiLockResponse(user.IsAiLocked, changes.ToList()))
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
        return units.ChangeAsync<AiLockChange>(
            accountId,
            authorAccountId,
            change => change.Id == changeId,
            async (_, account, attemptCancellationToken) =>
            {
                if (account is null)
                {
                    return AdminAccountChangeResult.AccountMissing;
                }

                if (account.IsAiLocked == isLocked)
                {
                    return AdminAccountChangeResult.Conflict;
                }

                var now = timeProvider.GetUtcNow();
                account.IsAiLocked = isLocked;
                // Lifting sets it as well, otherwise what arrived during the lock would be caught up
                account.AiExcludedUntil = now;
                context.Add(
                    new AiLockChange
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
