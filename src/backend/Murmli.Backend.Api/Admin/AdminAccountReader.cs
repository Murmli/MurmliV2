using System.Linq.Expressions;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccountReader(MurmliDbContext context, CreditLedger creditLedger)
{
    private const int MaximumHits = 25;

    private IQueryable<User> ActiveUsers => context.Users.AsNoTracking().Where(user => user.DeletionStartedAt == null);

    public async Task<AdminAccountResponse?> FindAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var users = await ActiveUsers.Where(user => user.Id == accountId).ToListAsync(cancellationToken);
        return (await CreateResponsesAsync(users, cancellationToken)).SingleOrDefault();
    }

    public Task<bool> ExistsAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        ActiveUsers.AnyAsync(user => user.Id == accountId, cancellationToken);

    public async Task<AdminAccountSearchResponse> SearchAsync(string namePart, CancellationToken cancellationToken = default)
    {
        var namePattern = namePart.EscapeLikePattern();
        var partPattern = "%" + namePattern + "%";
        // One more than the answer shows whether there are others
        var users = await ActiveUsers
            .Where(user => EF.Functions.ILike(user.DisplayName!, partPattern, "\\"))
            .OrderBy(user => EF.Functions.ILike(user.DisplayName!, namePattern, "\\") ? 0 : 1)
            .ThenBy(user => user.DisplayName)
            .ThenBy(user => user.CreatedAt)
            .ThenBy(user => user.Id)
            .Take(MaximumHits + 1)
            .ToListAsync(cancellationToken);
        return new AdminAccountSearchResponse(await CreateResponsesAsync([.. users.Take(MaximumHits)], cancellationToken), users.Count > MaximumHits);
    }

    public Task<IReadOnlyList<AdminAccountNameResponse>> ListAdminsAsync(CancellationToken cancellationToken = default) =>
        ListAsync(user => user.Roles.Contains(UserRole.Admin), cancellationToken);

    public Task<IReadOnlyList<AdminAccountNameResponse>> ListAiLockedAsync(CancellationToken cancellationToken = default) =>
        ListAsync(user => user.IsAiLocked, cancellationToken);

    public Task<IReadOnlyList<AdminAccountNameResponse>> ListLockedAsync(CancellationToken cancellationToken = default) =>
        ListAsync(user => user.IsLocked, cancellationToken);

    public async Task<IReadOnlyList<AdminAccountNameResponse>> ListAsync(Expression<Func<User, bool>> predicate, CancellationToken cancellationToken = default) =>
        await ActiveUsers
            .Where(predicate)
            .OrderBy(user => user.DisplayName)
            .ThenBy(user => user.CreatedAt)
            .ThenBy(user => user.Id)
            .Select(user => new AdminAccountNameResponse(user.Id, user.DisplayName))
            .ToListAsync(cancellationToken);

    private async Task<IReadOnlyList<AdminAccountResponse>> CreateResponsesAsync(List<User> users, CancellationToken cancellationToken)
    {
        var balances = await creditLedger.GetBalancesAsync([.. users.Select(user => user.Id)], cancellationToken);
        return
        [
            .. users.Join(
                balances,
                user => user.Id,
                balance => balance.AccountId,
                (user, balance) =>
                    new AdminAccountResponse(
                        user.Id,
                        user.DisplayName,
                        user.CreatedAt.ToUnixTimeMilliseconds(),
                        balance.Balance,
                        balance.IsPaidByOther,
                        balance.IsRefundLocked,
                        user.IsLocked
                    )
            ),
        ];
    }
}
