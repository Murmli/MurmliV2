using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed partial class RevenueCatCustomerRemover
{
    private readonly MurmliDbContext context;

    private readonly RevenueCatClient client;

    private readonly BillingSettingsReader settingsReader;

    private readonly TimeProvider timeProvider;

    private readonly ILogger<RevenueCatCustomerRemover> logger;

    internal RevenueCatCustomerRemover(
        MurmliDbContext context,
        RevenueCatClient client,
        BillingSettingsReader settingsReader,
        TimeProvider timeProvider,
        ILogger<RevenueCatCustomerRemover> logger
    )
    {
        this.context = context;
        this.client = client;
        this.settingsReader = settingsReader;
        this.timeProvider = timeProvider;
        this.logger = logger;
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

    // Throws RevenueCatUnavailableException and then keeps the time of the note
    internal async Task RemoveAgainAsync(Guid accountId, CancellationToken cancellationToken)
    {
        var retention = await settingsReader.GetAsync(BillingSettings.RevenueCatDeletionRetention, cancellationToken);
        var now = timeProvider.GetUtcNow();
        var keptSince = now - retention;
        if (
            !await context
                .Set<RevenueCatDeletion>()
                .AnyAsync(deletion => deletion.AccountId == accountId && deletion.DeletedAt >= keptSince, cancellationToken)
        )
        {
            LogCustomerUnknown(accountId);
            return;
        }

        await client.DeleteCustomerAsync(accountId, cancellationToken);
        // No update: another instance can have removed the note as expired during the request
        await context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO billing.revenuecat_deletions (account_id, deleted_at) VALUES ({accountId}, {now})
            ON CONFLICT (account_id) DO UPDATE SET deleted_at = excluded.deleted_at
            """,
            cancellationToken
        );
    }
}
