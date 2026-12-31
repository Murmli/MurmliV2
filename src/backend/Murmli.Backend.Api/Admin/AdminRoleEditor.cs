using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Database;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminRoleEditor(MurmliDbContext context, DatabaseUnits units, TimeProvider timeProvider)
{
    // Null for an account that does not exist or whose deletion has begun
    public async Task<AdminRoleResponse?> FindAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var role = await context
            .Users.Where(user => user.Id == accountId && user.DeletionStartedAt == null)
            .Select(user => new
            {
                IsGranted = user.Roles.Contains(UserRole.Admin),
                Changes = context
                    .Set<AdminRoleChange>()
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
                                change.IsGranted,
                                change.ChangedAt,
                                ChangedBy = author == null ? null : author.DisplayName,
                            }
                    )
                    .ToList(),
            })
            .SingleOrDefaultAsync(cancellationToken);
        return role is null
            ? null
            : new AdminRoleResponse(
                role.IsGranted,
                [
                    .. role.Changes.Select(change => new AdminRoleChangeResponse(
                        change.IsGranted,
                        change.ChangedAt.ToUnixTimeMilliseconds(),
                        change.ChangedBy
                    )),
                ]
            );
    }

    public async Task<AdminAccountChangeResult> ChangeAsync(
        Guid accountId,
        bool isGranted,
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
            attemptCancellationToken => ChangeInUnitAsync(changeId, accountId, isGranted, authorAccountId, attemptCancellationToken),
            // A replay after an ambiguous commit would take its own change for that of someone else
            verifyCancellationToken => context.Set<AdminRoleChange>().AnyAsync(change => change.Id == changeId, verifyCancellationToken),
            cancellationToken
        );
    }

    private async Task<AdminAccountChangeResult> ChangeInUnitAsync(
        Guid changeId,
        Guid accountId,
        bool isGranted,
        Guid authorAccountId,
        CancellationToken cancellationToken
    )
    {
        var accounts = await context.LockActiveAccountsAsync(authorAccountId, accountId, cancellationToken);
        if (accounts.SingleOrDefault(user => user.Id == authorAccountId) is not { } author)
        {
            return AdminAccountChangeResult.AuthorGone;
        }

        // Every change leaves the role to its author, so accounts that revoke it from each other cannot take it from everyone
        if (!author.Roles.Contains(UserRole.Admin))
        {
            return AdminAccountChangeResult.Conflict;
        }

        if (accounts.SingleOrDefault(user => user.Id == accountId) is not { } account)
        {
            return AdminAccountChangeResult.AccountMissing;
        }

        if (account.Roles.Contains(UserRole.Admin) == isGranted)
        {
            return AdminAccountChangeResult.Conflict;
        }

        if (isGranted && account.IsLocked)
        {
            return AdminAccountChangeResult.AccountLocked;
        }

        account.Roles = isGranted ? [.. account.Roles, UserRole.Admin] : [.. account.Roles.Where(role => role != UserRole.Admin)];
        context.Add(
            new AdminRoleChange
            {
                Id = changeId,
                AccountId = accountId,
                IsGranted = isGranted,
                ChangedAt = timeProvider.GetUtcNow(),
                AuthorAccountId = authorAccountId,
            }
        );
        await context.SaveChangesAsync(cancellationToken);
        return AdminAccountChangeResult.Stored;
    }
}
