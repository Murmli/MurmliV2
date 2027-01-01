using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Ai.Extensions;

internal static class MurmliDbContextExtensions
{
    // Every order is started for one of these accounts, asked again in the transaction of its debit: a lock committed before wins
    public static IQueryable<User> GetAccountsWithAi(this MurmliDbContext context) =>
        context.Users.Where(user => user.DeletionStartedAt == null && !user.IsAiLocked && !user.IsLocked);
}
