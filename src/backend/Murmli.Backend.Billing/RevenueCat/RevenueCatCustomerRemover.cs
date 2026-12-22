using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed class RevenueCatCustomerRemover
{
    private readonly MurmliDbContext context;

    private readonly RevenueCatClient client;

    private readonly TimeProvider timeProvider;

    internal RevenueCatCustomerRemover(MurmliDbContext context, RevenueCatClient client, TimeProvider timeProvider)
    {
        this.context = context;
        this.client = client;
        this.timeProvider = timeProvider;
    }

    // Expects that the account is marked as being deleted, so no refresh stores a subscription afterwards
    public async Task<bool> TryRemoveAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        // Before the request: a crash after it would lose the note, and a renewal can create the customer again at once
        await context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO billing.revenuecat_deletions (account_id, deleted_at)
            SELECT DISTINCT account_id, {timeProvider.GetUtcNow()} FROM billing.subscriptions WHERE account_id = {accountId}
            ON CONFLICT (account_id) DO UPDATE SET deleted_at = excluded.deleted_at
            """,
            cancellationToken
        );
        try
        {
            await client.DeleteCustomerAsync(accountId, cancellationToken);
            return true;
        }
        catch (RevenueCatUnavailableException)
        {
            return false;
        }
    }
}
