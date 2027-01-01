using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Extensions;

public static class MurmliDbContextExtensions
{
    // Everybody in a shared subscription, also the payer. An account without a row here pays for itself
    public static IQueryable<CreditPayer> GetCreditPayers(this MurmliDbContext context) =>
        context
            .Set<SharedSubscriptionMember>()
            .Join(
                context.Set<SharedSubscription>(),
                member => member.SharedSubscriptionId,
                shared => shared.Id,
                (member, shared) => new CreditPayer { AccountId = member.AccountId, PayerAccountId = shared.PayerAccountId }
            );

    // Holds back the mark of an account deletion until the unit has ended
    public static async Task<bool> LockActiveAccountForShareAsync(
        this MurmliDbContext context,
        Guid accountId,
        CancellationToken cancellationToken = default
    ) =>
        (
            await context
                .Database.SqlQuery<Guid>(
                    $"SELECT id AS \"Value\" FROM identity.users WHERE id = {accountId} AND deletion_started_at IS NULL FOR SHARE"
                )
                .ToListAsync(cancellationToken)
        ).Count > 0;
}
