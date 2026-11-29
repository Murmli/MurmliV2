using System.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Extensions;

namespace Murmli.Backend.Sync.Membership;

public sealed partial class SyncMembership
{
    private readonly MurmliDbContext context;

    private readonly SyncDataTypeRegistry registry;

    private readonly TimeProvider timeProvider;

    private readonly SyncMembershipOptions membershipOptions;

    private readonly string lockTimeout;

    private readonly ILogger<SyncMembership> logger;

    internal SyncMembership(
        MurmliDbContext context,
        SyncDataTypeRegistry registry,
        TimeProvider timeProvider,
        IOptions<SyncOptions> options,
        ILogger<SyncMembership> logger
    )
    {
        this.context = context;
        this.registry = registry;
        this.timeProvider = timeProvider;
        membershipOptions = options.Value.Membership;
        lockTimeout = options.Value.GetLockTimeoutSetting();
        this.logger = logger;
    }

    public async Task<SyncInvitationCreation> CreateInvitationAsync(
        Guid accountId,
        Guid scopeId,
        byte[] secretHash,
        CancellationToken cancellationToken = default
    )
    {
        var invitationId = Guid.NewGuid();
        var now = timeProvider.GetUtcNowInMilliseconds();
        var creation = await context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => InsertInvitationAsync(accountId, scopeId, invitationId, secretHash, now, attemptCancellationToken),
                // A replay after an ambiguous commit would insert the same id again and fail on the primary key
                verifyCancellationToken => context.Set<SyncInvitation>().AnyAsync(invitation => invitation.Id == invitationId, verifyCancellationToken),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
        if (creation.Rejection is null)
        {
            LogInvitationCreated(invitationId, scopeId);
        }

        return creation;
    }

    public async Task<SyncInvitationListing> ListInvitationsAsync(Guid accountId, Guid scopeId, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        var scope = await context.Set<SyncScope>().AsNoTracking().SingleOrDefaultAsync(scope => scope.Id == scopeId, cancellationToken);
        if (await ReadOwnerRejectionAsync(accountId, scope, cancellationToken) is { } rejection)
        {
            return new SyncInvitationListing(rejection, [], now);
        }

        var invitations = await context
            .Set<SyncInvitation>()
            .Where(invitation => invitation.ScopeId == scopeId && invitation.EndedAt == null && invitation.ExpiresAt > now)
            .OrderBy(invitation => invitation.ExpiresAt)
            .ThenBy(invitation => invitation.Id)
            .Select(invitation => new SyncInvitationSummary(invitation.Id, invitation.ExpiresAt))
            .ToListAsync(cancellationToken);
        return new SyncInvitationListing(Rejection: null, invitations, now);
    }

    public Task<string?> RevokeInvitationAsync(Guid accountId, Guid scopeId, Guid invitationId, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        return context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => EndInvitationAsync(accountId, scopeId, invitationId, now, attemptCancellationToken),
                // A replay after an ambiguous commit finds the invitation ended and changes nothing
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
    }

    private async Task<SyncInvitationCreation> InsertInvitationAsync(
        Guid accountId,
        Guid scopeId,
        Guid invitationId,
        byte[] secretHash,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        var scope = await context.LockScopeAsync(scopeId, cancellationToken);
        if (await ReadOwnerRejectionAsync(accountId, scope, cancellationToken) is { } rejection)
        {
            return new SyncInvitationCreation(rejection, Guid.Empty, default);
        }

        var validInvitationCount = await context
            .Set<SyncInvitation>()
            .CountAsync(
                invitation => invitation.ScopeId == scopeId && invitation.EndedAt == null && invitation.ExpiresAt > now,
                cancellationToken
            );
        if (validInvitationCount >= membershipOptions.MaxValidInvitationsPerScope)
        {
            return new SyncInvitationCreation(SyncMembershipRejection.InvitationLimitReached, Guid.Empty, default);
        }

        var expiresAt = now + membershipOptions.InvitationLifetime;
        context.Add(
            new SyncInvitation
            {
                Id = invitationId,
                ScopeId = scopeId,
                SecretHash = secretHash,
                ExpiresAt = expiresAt,
            }
        );
        await context.SaveChangesAsync(cancellationToken);
        return new SyncInvitationCreation(Rejection: null, invitationId, expiresAt);
    }

    private async Task<string?> EndInvitationAsync(
        Guid accountId,
        Guid scopeId,
        Guid invitationId,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        var scope = await context.LockScopeAsync(scopeId, cancellationToken);
        if (await ReadOwnerRejectionAsync(accountId, scope, cancellationToken) is { } rejection)
        {
            return rejection;
        }

        await context
            .Set<SyncInvitation>()
            .Where(invitation => invitation.Id == invitationId && invitation.ScopeId == scopeId && invitation.EndedAt == null)
            .ExecuteUpdateAsync(setters => setters.SetProperty(invitation => invitation.EndedAt, now), cancellationToken);
        return null;
    }

    private async Task<string?> ReadOwnerRejectionAsync(Guid accountId, SyncScope? scope, CancellationToken cancellationToken)
    {
        // Personal scopes have no root type, and neither has a kind whose root type is no longer registered
        if (
            scope is null
            || !registry.TryGetRoot(scope.Kind, out _)
            || !await context
                .Set<SyncMemberEntry>()
                .AnyAsync(
                    entry => entry.ScopeId == scope.Id && entry.AccountId == accountId && entry.State == SyncMemberState.Active,
                    cancellationToken
                )
        )
        {
            return SyncMembershipRejection.ScopeNotFound;
        }

        return scope.OwnerAccountId == accountId ? null : SyncMembershipRejection.NotScopeOwner;
    }
}
