using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminRoleEditor(MurmliDbContext context, AdminAccountUnits units, TimeProvider timeProvider)
{
    // Null for an account that does not exist or whose deletion has begun
    public Task<AdminRoleResponse?> FindAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        context
            .Users.Where(user => user.Id == accountId && user.DeletionStartedAt == null)
            .Select(user => new AdminRoleResponse(
                user.Roles.Contains(UserRole.Admin),
                context
                    .Set<AdminRoleChange>()
                    .Where(change => change.AccountId == user.Id)
                    .OrderByDescending(change => change.ChangedAt)
                    .ThenByDescending(change => change.Id)
                    .LeftJoin(
                        context.Users,
                        change => change.AuthorAccountId,
                        author => author.Id,
                        (change, author) =>
                            new AdminRoleChangeResponse(
                                change.IsGranted,
                                change.ChangedAt.ToUnixTimeMilliseconds(),
                                author == null ? null : author.DisplayName
                            )
                    )
                    .ToList()
            ))
            .SingleOrDefaultAsync(cancellationToken);

    public Task<AdminAccountChangeResult> ChangeAsync(
        Guid accountId,
        bool isGranted,
        Guid authorAccountId,
        CancellationToken cancellationToken = default
    )
    {
        var changeId = Guid.NewGuid();
        return units.ChangeAsync<AdminRoleChange>(
            accountId,
            authorAccountId,
            change => change.Id == changeId,
            async (author, account, attemptCancellationToken) =>
            {
                // Every change leaves the role to its author, so accounts that revoke it from each other cannot take it from everyone
                if (!author.Roles.Contains(UserRole.Admin))
                {
                    return AdminAccountChangeResult.Conflict;
                }

                if (account is null)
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
                await context.SaveChangesAsync(attemptCancellationToken);
                return AdminAccountChangeResult.Stored;
            },
            cancellationToken
        );
    }
}
