using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Extensions;

internal static class MurmliDbContextExtensions
{
    public static IQueryable<AdminLockChangeResponse> GetLockChanges<TChange>(this MurmliDbContext context, Guid accountId)
        where TChange : LockChange =>
        context
            .Set<TChange>()
            .Where(change => change.AccountId == accountId)
            .OrderByDescending(change => change.ChangedAt)
            .ThenByDescending(change => change.Id)
            .LeftJoin(
                context.Users,
                change => change.AuthorAccountId,
                author => author.Id,
                (change, author) =>
                    new AdminLockChangeResponse(
                        change.IsLocked,
                        change.Reason,
                        change.ChangedAt.ToUnixTimeMilliseconds(),
                        author == null ? null : author.DisplayName
                    )
            );
}
