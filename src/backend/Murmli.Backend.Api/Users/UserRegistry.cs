using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.AuthService;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Sync.Accounts;
using Npgsql;

namespace Murmli.Backend.Api.Users;

internal sealed partial class UserRegistry(
    MurmliDbContext context,
    AuthServiceClient authServiceClient,
    SyncAccountLifecycle syncAccountLifecycle,
    BillingSettingsReader billingSettingsReader,
    CreditLedger creditLedger,
    SharedSubscriptionMembership sharedSubscriptionMembership,
    RevenueCatCustomerRemover revenueCatCustomerRemover,
    IOptions<AdminOptions> adminOptions,
    TimeProvider timeProvider,
    ILogger<UserRegistry> logger
)
{
    private static readonly TimeSpan DeletionRecordRetention = TimeSpan.FromHours(24);

    public async Task<User?> GetOrCreateAsync(
        string authUserId,
        DateTimeOffset? issuedAt,
        bool isInitialAdmin,
        CancellationToken cancellationToken = default
    )
    {
        if (await FindAsync(authUserId, cancellationToken) is { } existingUser)
        {
            return existingUser;
        }

        if (await IsDeletedAfterIssuanceAsync(authUserId, issuedAt, cancellationToken))
        {
            return null;
        }

        var startingCredits = await billingSettingsReader.GetAsync(BillingSettings.StartingCredits, cancellationToken);
        var now = timeProvider.GetUtcNow();
        var user = new User
        {
            Id = Guid.NewGuid(),
            AuthUserId = authUserId,
            CreatedAt = now,
            LastRequestOn = DateOnly.FromDateTime(now.UtcDateTime),
            DisplayName = DisplayNames.CreateRandom(),
            Roles = isInitialAdmin || authUserId == adminOptions.Value.LocalTestUserId ? [UserRole.Admin] : [],
        };
        context.Users.Add(user);
        creditLedger.AddStartingCredits(user.Id, startingCredits, now);
        try
        {
            await context.SaveChangesAsync(cancellationToken);
        }
        // The table instead of the index on auth_user_id: a replay after an ambiguous commit violates the primary key first
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation } postgresException
                && postgresException.TableName == context.Users.EntityType.GetTableName()
            )
        {
            // A concurrent first request of the same user inserted the row in the meantime, a concurrent deletion may have removed it again
            context.ChangeTracker.Clear();
            return await FindAsync(authUserId, cancellationToken);
        }

        creditLedger.RecordCommittedBookings();
        LogUserCreated(user.Id);
        return user;
    }

    public Task AssignDisplayNameAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        syncAccountLifecycle.EnsureDisplayNameAsync(accountId, DisplayNames.CreateRandom(), cancellationToken);

    public async Task<UserDeletionResult> DeleteAsync(string authUserId, CancellationToken cancellationToken = default)
    {
        var userId = await context.Users.FindIdAsync(authUserId, cancellationToken);
        await AddDeletionRecordAsync(authUserId, cancellationToken);
        if (userId is { } accountId)
        {
            await syncAccountLifecycle.MarkDeletingAsync(accountId, cancellationToken);
        }

        return await CompleteDeletionAsync(authUserId, cancellationToken);
    }

    public async Task<UserDeletionResult> CompleteDeletionAsync(string authUserId, CancellationToken cancellationToken = default)
    {
        var userId = await context.Users.FindIdAsync(authUserId, cancellationToken);
        if (userId is { } accountId)
        {
            // First: a step that fails after it must not leave a join open
            await sharedSubscriptionMembership.EndForDeletionAsync(accountId, cancellationToken);
            await syncAccountLifecycle.DeleteOwnedScopesAsync(accountId, cancellationToken);
            await syncAccountLifecycle.EndMembershipsAsync(accountId, cancellationToken);
            if (!await revenueCatCustomerRemover.TryRemoveAsync(accountId, cancellationToken))
            {
                return UserDeletionResult.Failed;
            }
        }

        var result = await authServiceClient.TryDeleteUserAsync(authUserId, cancellationToken);
        if (result == UserDeletionResult.Failed)
        {
            return result;
        }

        // Written after the deletion in auth, so no token the user can still present is newer than this record
        var deletedAt = await AddDeletionRecordAsync(authUserId, cancellationToken);
        await context.Users.Where(user => user.AuthUserId == authUserId).ExecuteDeleteAsync(cancellationToken);
        await context
            .DeletedUsers.Where(deletedUser => deletedUser.DeletedAt < deletedAt - DeletionRecordRetention)
            .ExecuteDeleteAsync(cancellationToken);

        LogUserDeleted(userId);
        return result;
    }

    private async Task<DateTimeOffset> AddDeletionRecordAsync(string authUserId, CancellationToken cancellationToken)
    {
        var deletedAt = timeProvider.GetUtcNow();
        context.DeletedUsers.Add(new DeletedUser { AuthUserId = authUserId, DeletedAt = deletedAt });
        await context.SaveChangesAsync(cancellationToken);
        return deletedAt;
    }

    private Task<User?> FindAsync(string authUserId, CancellationToken cancellationToken) =>
        context.Users.SingleOrDefaultAsync(user => user.AuthUserId == authUserId, cancellationToken);

    private Task<bool> IsDeletedAfterIssuanceAsync(
        string authUserId,
        DateTimeOffset? issuedAt,
        CancellationToken cancellationToken
    ) =>
        context.DeletedUsers.AnyAsync(
            deletedUser => deletedUser.AuthUserId == authUserId && (issuedAt == null || deletedUser.DeletedAt >= issuedAt),
            cancellationToken
        );
}
