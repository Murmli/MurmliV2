using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Database;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccountLockEditor(MurmliDbContext context, DatabaseUnits units, CreditLedger creditLedger, TimeProvider timeProvider)
{
    // Null for an account that does not exist or whose deletion has begun
    public async Task<AdminAccountLockResponse?> FindAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var account = await context
            .Users.Where(user => user.Id == accountId && user.DeletionStartedAt == null)
            .Select(user => new
            {
                user.IsLocked,
                HasAdminRole = user.Roles.Contains(UserRole.Admin),
                Changes = context
                    .Set<AccountLockChange>()
                    .Where(change => change.AccountId == user.Id)
                    .OrderByDescending(change => change.ChangedAt)
                    .ThenByDescending(change => change.Id)
                    .LeftJoin(
                        context.Users,
                        change => change.AuthorAccountId,
                        author => author.Id,
                        (change, author) =>
                            new
                            {
                                change.IsLocked,
                                change.Reason,
                                change.ChangedAt,
                                ChangedBy = author == null ? null : author.DisplayName,
                            }
                    )
                    .ToList(),
            })
            .SingleOrDefaultAsync(cancellationToken);
        return account is null
            ? null
            : new AdminAccountLockResponse(
                account.IsLocked,
                account.HasAdminRole,
                [
                    .. account.Changes.Select(change => new AdminLockChangeResponse(
                        change.IsLocked,
                        change.Reason,
                        change.ChangedAt.ToUnixTimeMilliseconds(),
                        change.ChangedBy
                    )),
                ]
            );
    }

    public async Task<AdminAccountChangeResult> ChangeAsync(
        Guid accountId,
        bool isLocked,
        string reason,
        Guid authorAccountId,
        CancellationToken cancellationToken = default
    )
    {
        if (accountId == authorAccountId)
        {
            return AdminAccountChangeResult.OwnAccount;
        }

        var changeId = Guid.NewGuid();
        return await units.ExecuteAsync(
            attemptCancellationToken => ChangeInUnitAsync(changeId, accountId, isLocked, reason, authorAccountId, attemptCancellationToken),
            // A replay after an ambiguous commit would take its own change for that of someone else
            verifyCancellationToken => context.Set<AccountLockChange>().AnyAsync(change => change.Id == changeId, verifyCancellationToken),
            cancellationToken
        );
    }

    private async Task<AdminAccountChangeResult> ChangeInUnitAsync(
        Guid changeId,
        Guid accountId,
        bool isLocked,
        string reason,
        Guid authorAccountId,
        CancellationToken cancellationToken
    )
    {
        var accounts = await context.LockActiveAccountsAsync(authorAccountId, accountId, cancellationToken);
        if (accounts.All(user => user.Id != authorAccountId))
        {
            return AdminAccountChangeResult.AuthorGone;
        }

        if (accounts.SingleOrDefault(user => user.Id == accountId) is not { } account)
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
        await context.SaveChangesAsync(cancellationToken);
        await creditLedger.MarkAccessChangedAsync([accountId], cancellationToken);
        return AdminAccountChangeResult.Stored;
    }
}
