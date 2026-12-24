using System.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Extensions;
using Murmli.Backend.Sync.Live;
using Murmli.Backend.Sync.Processing;
using Npgsql;

namespace Murmli.Backend.Sync.Membership;

public sealed partial class SyncMembership
{
    private const string JoinKind = "join";

    private const string PreviewKind = "preview";

    private const string RemoveMemberKind = "removeMember";

    private const string LeaveKind = "leave";

    private const string EndSharingKind = "endSharing";

    private const string OfferOwnershipKind = "offerOwnership";

    private const string WithdrawOwnershipOfferKind = "withdrawOwnershipOffer";

    private const string AcceptOwnershipOfferKind = "acceptOwnershipOffer";

    private const string DeclineOwnershipOfferKind = "declineOwnershipOffer";

    private readonly MurmliDbContext context;

    private readonly SyncDataTypeRegistry registry;

    private readonly SyncAccountLifecycle accountLifecycle;

    private readonly ISyncAccountAccessSource accessSource;

    private readonly TimeProvider timeProvider;

    private readonly SyncMembershipOptions membershipOptions;

    private readonly string lockTimeout;

    private readonly ILogger<SyncMembership> logger;

    internal SyncMembership(
        MurmliDbContext context,
        SyncDataTypeRegistry registry,
        SyncAccountLifecycle accountLifecycle,
        ISyncAccountAccessSource accessSource,
        TimeProvider timeProvider,
        IOptions<SyncOptions> options,
        ILogger<SyncMembership> logger
    )
    {
        this.context = context;
        this.registry = registry;
        this.accountLifecycle = accountLifecycle;
        this.accessSource = accessSource;
        this.timeProvider = timeProvider;
        membershipOptions = options.Value.Membership;
        lockTimeout = options.Value.GetLockTimeoutSetting();
        this.logger = logger;
    }

    private string? AccountForeignKeyName =>
        context.Model.FindEntityType(typeof(ProcessedSyncCommand))!.GetForeignKeys().Single().GetConstraintName();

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

    public async Task<SyncInvitationPreview> PreviewInvitationAsync(Guid accountId, byte[] secretHash, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        var invitation = await context
            .Set<SyncInvitation>()
            .Where(invitation => invitation.SecretHash == secretHash)
            .Join(
                context.Set<SyncScope>(),
                invitation => invitation.ScopeId,
                scope => scope.Id,
                (invitation, scope) => new
                {
                    invitation.Id,
                    invitation.ScopeId,
                    invitation.ExpiresAt,
                    invitation.EndedAt,
                    scope.Kind,
                    scope.OwnerAccountId,
                }
            )
            .SingleOrDefaultAsync(cancellationToken);
        if (invitation is null || !registry.TryGetRoot(invitation.Kind, out var root))
        {
            return RejectPreview(SyncMembershipRejection.InvitationNotFound, invitation?.Id, invitation?.ScopeId);
        }

        // A member may look at the scope again after the invitation ended
        var isMember = await IsActiveMemberAsync(accountId, invitation.ScopeId, cancellationToken);
        if (!isMember && invitation.EndedAt is not null)
        {
            return RejectPreview(SyncMembershipRejection.InvitationNotFound, invitation.Id, invitation.ScopeId);
        }

        if (!isMember && invitation.ExpiresAt <= now)
        {
            return RejectPreview(SyncMembershipRejection.InvitationExpired, invitation.Id, invitation.ScopeId);
        }

        var label = await root.ReadScopeLabelAsync(context, invitation.ScopeId, cancellationToken);
        var ownerName = await context
            .Users.Where(user => user.Id == invitation.OwnerAccountId)
            .Select(user => user.DisplayName)
            .SingleOrDefaultAsync(cancellationToken);
        return new SyncInvitationPreview(Rejection: null, invitation.Kind, label, ownerName ?? "", isMember);
    }

    public async Task<SyncMembershipResult> JoinAsync(
        Guid accountId,
        Guid operationId,
        byte[] secretHash,
        CancellationToken cancellationToken = default
    )
    {
        // Before the invitation lookup, so a repeated join gets its first answer even after the invitation is gone
        if (await SyncClaims.ReadStoredOrDefaultAsync(context, accountId, operationId, cancellationToken) is { } stored)
        {
            return stored.Kind == JoinKind
                ? FromStored(stored)
                : LogJoin(Rejected(SyncMembershipRejection.OperationConflict), invitationId: null, scopeId: null);
        }

        var invitation = await context
            .Set<SyncInvitation>()
            .Where(invitation => invitation.SecretHash == secretHash)
            .Select(invitation => new { invitation.Id, invitation.ScopeId })
            .SingleOrDefaultAsync(cancellationToken);
        if (invitation is null)
        {
            return LogJoin(Rejected(SyncMembershipRejection.InvitationNotFound), invitationId: null, scopeId: null);
        }

        if (await accountLifecycle.EnsurePersonalScopeAsync(accountId, cancellationToken) == SyncBootstrapResult.AccountGone)
        {
            return LogJoin(Rejected(SyncMembershipRejection.AccountGone), invitation.Id, invitation.ScopeId);
        }

        var now = timeProvider.GetUtcNowInMilliseconds();
        var claim = CreateClaim(accountId, operationId, JoinKind, invitation.ScopeId, invitation.ScopeId, now);
        var (result, isReplay) = await RunOperationAsync(
            claim,
            attemptCancellationToken => JoinScopeAsync(claim, invitation.Id, now, attemptCancellationToken),
            cancellationToken
        );
        return isReplay ? result : LogJoin(result, invitation.Id, invitation.ScopeId);
    }

    public Task<SyncMembershipResult> RemoveMemberAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        Guid memberId,
        CancellationToken cancellationToken = default
    )
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        var claim = CreateClaim(accountId, operationId, RemoveMemberKind, scopeId, memberId, now);
        return RunLoggedOperationAsync(
            claim,
            attemptCancellationToken => RemoveMemberEntryAsync(claim, memberId, now, attemptCancellationToken),
            cancellationToken
        );
    }

    public Task<SyncMembershipResult> LeaveAsync(Guid accountId, Guid operationId, Guid scopeId, CancellationToken cancellationToken = default)
    {
        var claim = CreateClaim(accountId, operationId, LeaveKind, scopeId, scopeId, timeProvider.GetUtcNowInMilliseconds());
        return RunLoggedOperationAsync(claim, attemptCancellationToken => LeaveScopeAsync(claim, attemptCancellationToken), cancellationToken);
    }

    public Task<SyncMembershipResult> EndSharingAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        CancellationToken cancellationToken = default
    )
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        var claim = CreateClaim(accountId, operationId, EndSharingKind, scopeId, scopeId, now);
        return RunLoggedOperationAsync(
            claim,
            attemptCancellationToken => EndScopeSharingAsync(claim, now, attemptCancellationToken),
            cancellationToken
        );
    }

    public Task<SyncMembershipResult> OfferOwnershipAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        Guid memberId,
        CancellationToken cancellationToken = default
    )
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        var claim = CreateClaim(accountId, operationId, OfferOwnershipKind, scopeId, memberId, now);
        return RunLoggedOperationAsync(
            claim,
            attemptCancellationToken => OfferScopeOwnershipAsync(claim, memberId, now, attemptCancellationToken),
            cancellationToken
        );
    }

    public Task<SyncMembershipResult> WithdrawOwnershipOfferAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        CancellationToken cancellationToken = default
    )
    {
        var claim = CreateClaim(accountId, operationId, WithdrawOwnershipOfferKind, scopeId, scopeId, timeProvider.GetUtcNowInMilliseconds());
        return RunLoggedOperationAsync(
            claim,
            attemptCancellationToken => WithdrawScopeOwnershipOfferAsync(claim, attemptCancellationToken),
            cancellationToken
        );
    }

    public Task<SyncMembershipResult> AcceptOwnershipOfferAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        CancellationToken cancellationToken = default
    )
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        var claim = CreateClaim(accountId, operationId, AcceptOwnershipOfferKind, scopeId, scopeId, now);
        return RunLoggedOperationAsync(
            claim,
            attemptCancellationToken => AcceptScopeOwnershipOfferAsync(claim, now, attemptCancellationToken),
            cancellationToken
        );
    }

    public Task<SyncMembershipResult> DeclineOwnershipOfferAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        CancellationToken cancellationToken = default
    )
    {
        var claim = CreateClaim(accountId, operationId, DeclineOwnershipOfferKind, scopeId, scopeId, timeProvider.GetUtcNowInMilliseconds());
        return RunLoggedOperationAsync(
            claim,
            attemptCancellationToken => DeclineScopeOwnershipOfferAsync(claim, attemptCancellationToken),
            cancellationToken
        );
    }

    private static SyncMembershipResult Rejected(string reason) => new(SyncResultStatus.Rejected.Key, reason, ScopeId: null);

    private static SyncMembershipResult FromStored(SyncStoredClaim stored) => new(stored.Status.Key, stored.Reason, stored.ScopeId);

    private static ProcessedSyncCommand CreateClaim(
        Guid accountId,
        Guid operationId,
        string kind,
        Guid scopeId,
        Guid recordId,
        DateTimeOffset now
    ) =>
        new()
        {
            AccountId = accountId,
            CommandId = operationId,
            Kind = kind,
            ScopeId = scopeId,
            // No data type has an empty name, so the row never passes for a command on a record
            DataType = "",
            RecordId = recordId,
            ProcessedAt = now,
            RetainFrom = now,
        };

    private SyncInvitationPreview RejectPreview(string rejection, Guid? invitationId, Guid? scopeId)
    {
        LogInvitationUsed(PreviewKind, invitationId, scopeId, SyncResultStatus.Rejected.Key, rejection);
        return new SyncInvitationPreview(rejection, Kind: "", Label: "", OwnerName: "", IsMember: false);
    }

    private SyncMembershipResult LogJoin(SyncMembershipResult result, Guid? invitationId, Guid? scopeId)
    {
        LogInvitationUsed(JoinKind, invitationId, scopeId, result.Status, result.Reason);
        return result;
    }

    private async Task<SyncMembershipResult> RunLoggedOperationAsync(
        ProcessedSyncCommand claim,
        Func<CancellationToken, Task<SyncMembershipResult>> applyAsync,
        CancellationToken cancellationToken
    )
    {
        var (result, isReplay) = await RunOperationAsync(claim, applyAsync, cancellationToken);
        if (!isReplay && result.Reason is { } reason)
        {
            LogMembershipOperationRejected(claim.CommandId, claim.Kind, claim.ScopeId, reason);
        }

        return result;
    }

    private async Task<(SyncMembershipResult Result, bool IsReplay)> RunOperationAsync(
        ProcessedSyncCommand claim,
        Func<CancellationToken, Task<SyncMembershipResult>> applyAsync,
        CancellationToken cancellationToken
    )
    {
        try
        {
            try
            {
                return await RunOperationOnceAsync(claim, applyAsync, cancellationToken);
            }
            catch (SyncClaimRaceException)
            {
                return await RunOperationOnceAsync(claim, applyAsync, cancellationToken);
            }
        }
        catch (PostgresException exception)
            when (exception.SqlState == PostgresErrorCodes.ForeignKeyViolation && exception.ConstraintName == AccountForeignKeyName)
        {
            return (Rejected(SyncMembershipRejection.AccountGone), IsReplay: false);
        }
        catch (SyncAccountGoneException)
        {
            return (Rejected(SyncMembershipRejection.AccountGone), IsReplay: false);
        }
    }

    private Task<(SyncMembershipResult Result, bool IsReplay)> RunOperationOnceAsync(
        ProcessedSyncCommand claim,
        Func<CancellationToken, Task<SyncMembershipResult>> applyAsync,
        CancellationToken cancellationToken
    ) =>
        context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => ClaimAndApplyAsync(claim, applyAsync, attemptCancellationToken),
                // A replay after an ambiguous commit finds the claim and returns the stored result
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );

    private async Task<(SyncMembershipResult Result, bool IsReplay)> ClaimAndApplyAsync(
        ProcessedSyncCommand claim,
        Func<CancellationToken, Task<SyncMembershipResult>> applyAsync,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        if (!await SyncClaims.ClaimAsync(context, claim, lockTimeout, cancellationToken))
        {
            var stored = await SyncClaims.ReadStoredAsync(context, claim.AccountId, claim.CommandId, cancellationToken);
            return stored.Kind == claim.Kind && stored.ScopeId == claim.ScopeId && stored.RecordId == claim.RecordId
                ? (FromStored(stored), IsReplay: true)
                : (Rejected(SyncMembershipRejection.OperationConflict), IsReplay: false);
        }

        return (await applyAsync(cancellationToken), IsReplay: false);
    }

    private async Task<SyncMembershipResult> JoinScopeAsync(
        ProcessedSyncCommand claim,
        Guid invitationId,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var accountId = claim.AccountId;
        var scopeId = claim.ScopeId;
        // An exception rolls the claim back, so a join that finds the account gone stores nothing
        if (await context.LockPersonalScopeAsync(accountId, cancellationToken) is null)
        {
            throw new SyncAccountGoneException();
        }

        var foreignScopeSlots = ForeignScopeSlotsOf(accountId);
        var joiner = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => new
            {
                IsBeingDeleted = user.DeletionStartedAt != null,
                user.DisplayName,
                ForeignScopeCount = foreignScopeSlots.Count(),
            })
            .SingleOrDefaultAsync(cancellationToken);
        if (joiner is not { IsBeingDeleted: false })
        {
            throw new SyncAccountGoneException();
        }

        var scope = await context.LockScopeAsync(scopeId, cancellationToken);
        if (scope is null || !registry.TryGetRoot(scope.Kind, out var root))
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.InvitationNotFound, cancellationToken);
        }

        var existingEntry = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scopeId && entry.AccountId == accountId)
            .Select(entry => new { entry.Id, entry.State })
            .SingleOrDefaultAsync(cancellationToken);
        if (existingEntry?.State == SyncMemberState.Active)
        {
            return await StoreResultAsync(claim, rejection: null, cancellationToken);
        }

        if (await ReadJoinRejectionAsync(invitationId, scopeId, root, joiner.ForeignScopeCount, now, cancellationToken) is { } rejection)
        {
            return await StoreResultAsync(claim, rejection, cancellationToken);
        }

        var name = joiner.DisplayName ?? "";
        if (existingEntry is null)
        {
            context.Add(
                new SyncMemberEntry
                {
                    Id = Guid.NewGuid(),
                    ScopeId = scopeId,
                    AccountId = accountId,
                    Name = name,
                    Role = SyncMemberRole.Member.Key,
                    State = SyncMemberState.Active,
                    CreatedAt = now,
                }
            );
        }
        else
        {
            // A former entry keeps its id, so records that still name it point to the member again
            await context
                .Set<SyncMemberEntry>()
                .Where(formerEntry => formerEntry.Id == existingEntry.Id)
                .ExecuteUpdateAsync(
                    setters =>
                        setters
                            .SetProperty(formerEntry => formerEntry.State, SyncMemberState.Active)
                            .SetProperty(formerEntry => formerEntry.Role, SyncMemberRole.Member.Key)
                            .SetProperty(formerEntry => formerEntry.Name, name),
                    cancellationToken
                );
        }

        // A later removal by the owner must not count as the account's own after this rejoin
        await context
            .Set<SyncDeparture>()
            .Where(departure => departure.AccountId == accountId && departure.ScopeId == scopeId)
            .ExecuteDeleteAsync(cancellationToken);
        scope.Version++;
        await NotifyMembersAsync(claim, scope, [accountId], cancellationToken);
        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> RemoveMemberEntryAsync(
        ProcessedSyncCommand claim,
        Guid memberId,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (await ReadOwnerRejectionAsync(claim.AccountId, scope, cancellationToken) is { } rejection)
        {
            return await StoreResultAsync(claim, rejection, cancellationToken);
        }

        var removedEntry = await context
            .Set<SyncMemberEntry>()
            .Where(entry =>
                entry.Id == memberId
                && entry.ScopeId == scope.Id
                && entry.State == SyncMemberState.Active
                && entry.Role != SyncMemberRole.Owner.Key
            )
            .Select(entry => new { entry.AccountId })
            .SingleOrDefaultAsync(cancellationToken);
        if (removedEntry is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.MemberNotFound, cancellationToken);
        }

        await SyncMemberEntries.EndAsync(context, registry, scope, [memberId], cancellationToken);
        await EndOpenInvitationsAsync(scope.Id, now, cancellationToken);
        scope.Version++;
        await NotifyMembersAsync(claim, scope, removedEntry.AccountId is { } removedAccountId ? [removedAccountId] : [], cancellationToken);
        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> LeaveScopeAsync(ProcessedSyncCommand claim, CancellationToken cancellationToken)
    {
        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null || !registry.TryGetRoot(scope.Kind, out _))
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        var ownEntryId = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scope.Id && entry.AccountId == claim.AccountId && entry.State == SyncMemberState.Active)
            .Select(entry => (Guid?)entry.Id)
            .SingleOrDefaultAsync(cancellationToken);
        if (ownEntryId is not { } entryId)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (scope.OwnerAccountId == claim.AccountId)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.OwnerCannotLeave, cancellationToken);
        }

        await SyncMemberEntries.EndAsync(context, registry, scope, [entryId], cancellationToken);
        context.Add(new SyncDeparture { AccountId = claim.AccountId, ScopeId = scope.Id });
        scope.Version++;
        await NotifyMembersAsync(claim, scope, [claim.AccountId], cancellationToken);
        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> EndScopeSharingAsync(
        ProcessedSyncCommand claim,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (await ReadOwnerRejectionAsync(claim.AccountId, scope, cancellationToken) is { } rejection)
        {
            return await StoreResultAsync(claim, rejection, cancellationToken);
        }

        var memberEntries = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scope.Id && entry.State == SyncMemberState.Active && entry.Role != SyncMemberRole.Owner.Key)
            .Select(entry => new { entry.Id, entry.AccountId })
            .ToListAsync(cancellationToken);
        var endedCount = await SyncMemberEntries.EndAsync(
            context,
            registry,
            scope,
            [.. memberEntries.Select(entry => entry.Id)],
            cancellationToken
        );
        await EndOpenInvitationsAsync(scope.Id, now, cancellationToken);
        if (endedCount > 0)
        {
            scope.Version++;
            await NotifyMembersAsync(
                claim,
                scope,
                [.. memberEntries.Where(entry => entry.AccountId != null).Select(entry => entry.AccountId!.Value)],
                cancellationToken
            );
        }

        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> OfferScopeOwnershipAsync(
        ProcessedSyncCommand claim,
        Guid memberId,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        // Like a join, the owner's personal scope comes first, so an offer and a join of the owner never pass the foreign limit together
        await context.LockPersonalScopeAsync(claim.AccountId, cancellationToken);
        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (await ReadOwnerRejectionAsync(claim.AccountId, scope, cancellationToken) is { } rejection)
        {
            return await StoreResultAsync(claim, rejection, cancellationToken);
        }

        var recipient = await context
            .Set<SyncMemberEntry>()
            .Where(entry =>
                entry.Id == memberId
                && entry.ScopeId == scope.Id
                && entry.State == SyncMemberState.Active
                && entry.Role == SyncMemberRole.Member.Key
            )
            .Select(entry => new { HoldsOffer = entry.OwnershipOfferedAt != null })
            .SingleOrDefaultAsync(cancellationToken);
        if (recipient is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.MemberNotFound, cancellationToken);
        }

        if (recipient.HoldsOffer)
        {
            return await StoreResultAsync(claim, rejection: null, cancellationToken);
        }

        // Replacing an open offer keeps the number of reserved slots
        var hasOpenOffer = await context
            .Set<SyncMemberEntry>()
            .AnyAsync(entry => entry.ScopeId == scope.Id && entry.OwnershipOfferedAt != null, cancellationToken);
        if (
            !hasOpenOffer
            && await ForeignScopeSlotsOf(claim.AccountId).CountAsync(cancellationToken) >= membershipOptions.MaxForeignScopesPerAccount
        )
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.MembershipLimitReached, cancellationToken);
        }

        // Postgres checks the unique index on open offers row by row, not at the end of the statement, so the replaced offer ends in an earlier statement
        await ClearOwnershipOfferAsync(context.Set<SyncMemberEntry>().Where(entry => entry.ScopeId == scope.Id), cancellationToken);
        await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.Id == memberId)
            .ExecuteUpdateAsync(setters => setters.SetProperty(entry => entry.OwnershipOfferedAt, now), cancellationToken);
        scope.Version++;
        await NotifyMembersAsync(claim, scope, touchedAccountIds: [], cancellationToken);
        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> WithdrawScopeOwnershipOfferAsync(ProcessedSyncCommand claim, CancellationToken cancellationToken)
    {
        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (await ReadOwnerRejectionAsync(claim.AccountId, scope, cancellationToken) is { } rejection)
        {
            return await StoreResultAsync(claim, rejection, cancellationToken);
        }

        if (await ClearOwnershipOfferAsync(context.Set<SyncMemberEntry>().Where(entry => entry.ScopeId == scope.Id), cancellationToken) > 0)
        {
            scope.Version++;
            await NotifyMembersAsync(claim, scope, touchedAccountIds: [], cancellationToken);
        }

        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> AcceptScopeOwnershipOfferAsync(
        ProcessedSyncCommand claim,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var accountId = claim.AccountId;
        // A scope's kind never changes, so it is read before the locks and the owned count can run under the personal scope lock
        var scopeKind = await context
            .Set<SyncScope>()
            .Where(scope => scope.Id == claim.ScopeId)
            .Select(scope => scope.Kind)
            .SingleOrDefaultAsync(cancellationToken);
        if (scopeKind is null || !registry.TryGetRoot(scopeKind, out var root))
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        // Like a root create, so an accept and a root create of the recipient never pass the owned limit together
        var hasPersonalScope = await context.LockPersonalScopeAsync(accountId, cancellationToken) is not null;
        var ownedScopes = context.OwnedScopesOf(accountId, scopeKind);
        var recipient = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => new { IsBeingDeleted = user.DeletionStartedAt != null, OwnedScopeCount = ownedScopes.Count() })
            .SingleOrDefaultAsync(cancellationToken);
        if (recipient is not { IsBeingDeleted: false })
        {
            throw new SyncAccountGoneException();
        }

        // A join and a root create both create the personal scope first, so an account without one is a member nowhere
        if (!hasPersonalScope)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        var ownEntry = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scope.Id && entry.AccountId == accountId && entry.State == SyncMemberState.Active)
            .Select(entry => new { entry.Id, HoldsOffer = entry.OwnershipOfferedAt != null })
            .SingleOrDefaultAsync(cancellationToken);
        if (ownEntry is null)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (!ownEntry.HoldsOffer)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.OwnershipOfferNotFound, cancellationToken);
        }

        // The deletion of the owner's account deletes the scope, and a transfer must not take it out of that deletion
        if (await context.Users.AnyAsync(user => user.Id == scope.OwnerAccountId && user.DeletionStartedAt != null, cancellationToken))
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        if (!(await accessSource.ReadAsync(accountId, cancellationToken)).MayTakeOverOwnership)
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.AccountMayNotTakeOverOwnership, cancellationToken);
        }

        if (recipient.OwnedScopeCount >= registry.GetMaximumOwnedScopesPerAccount(root))
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.OwnedScopeLimitReached, cancellationToken);
        }

        // Postgres checks the unique index on the owner entry row by row, not at the end of the statement, so the previous owner steps down in an earlier statement
        await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scope.Id && entry.Role == SyncMemberRole.Owner.Key)
            .ExecuteUpdateAsync(setters => setters.SetProperty(entry => entry.Role, SyncMemberRole.Member.Key), cancellationToken);
        await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.Id == ownEntry.Id)
            .ExecuteUpdateAsync(
                setters =>
                    setters
                        .SetProperty(entry => entry.Role, SyncMemberRole.Owner.Key)
                        .SetProperty(entry => entry.OwnershipOfferedAt, (DateTimeOffset?)null),
                cancellationToken
            );
        await EndOpenInvitationsAsync(scope.Id, now, cancellationToken);
        scope.OwnerAccountId = accountId;
        scope.Version++;
        await NotifyMembersAsync(claim, scope, touchedAccountIds: [], cancellationToken);
        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    private async Task<SyncMembershipResult> DeclineScopeOwnershipOfferAsync(ProcessedSyncCommand claim, CancellationToken cancellationToken)
    {
        var scope = await context.LockScopeAsync(claim.ScopeId, cancellationToken);
        if (scope is null || !registry.TryGetRoot(scope.Kind, out _) || !await IsActiveMemberAsync(claim.AccountId, scope.Id, cancellationToken))
        {
            return await StoreResultAsync(claim, SyncMembershipRejection.ScopeNotFound, cancellationToken);
        }

        var ownEntry = context.Set<SyncMemberEntry>().Where(entry => entry.ScopeId == scope.Id && entry.AccountId == claim.AccountId);
        if (await ClearOwnershipOfferAsync(ownEntry, cancellationToken) > 0)
        {
            scope.Version++;
            await NotifyMembersAsync(claim, scope, touchedAccountIds: [], cancellationToken);
        }

        return await StoreResultAsync(claim, rejection: null, cancellationToken);
    }

    // The active entries are read after the change, so the caller adds what that read misses: the accounts the operation removed and a new entry saved only with the result
    private async Task NotifyMembersAsync(
        ProcessedSyncCommand claim,
        SyncScope scope,
        IReadOnlyCollection<Guid> touchedAccountIds,
        CancellationToken cancellationToken
    ) =>
        await SyncLiveNotifications.NotifyAsync(
            context,
            [.. await SyncLiveNotifications.ReadVisibleAccountIdsAsync(context, scope, cancellationToken), .. touchedAccountIds],
            claim.AccountId,
            originDeviceId: null,
            cancellationToken
        );

    private static Task<int> ClearOwnershipOfferAsync(IQueryable<SyncMemberEntry> entries, CancellationToken cancellationToken) =>
        entries
            .Where(entry => entry.OwnershipOfferedAt != null)
            .ExecuteUpdateAsync(setters => setters.SetProperty(entry => entry.OwnershipOfferedAt, (DateTimeOffset?)null), cancellationToken);

    // An open offer reserves a slot of the scope's owner, so accepting it never lifts the previous owner above the foreign limit
    private IQueryable<Guid> ForeignScopeSlotsOf(Guid accountId) =>
        context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.AccountId == accountId && entry.State == SyncMemberState.Active && entry.Role != SyncMemberRole.Owner.Key)
            .Select(entry => entry.ScopeId)
            .Concat(
                context
                    .Set<SyncScope>()
                    .Where(scope =>
                        scope.OwnerAccountId == accountId
                        && context.Set<SyncMemberEntry>().Any(entry => entry.ScopeId == scope.Id && entry.OwnershipOfferedAt != null)
                    )
                    .Select(scope => scope.Id)
            );

    private Task EndOpenInvitationsAsync(Guid scopeId, DateTimeOffset now, CancellationToken cancellationToken) =>
        context
            .Set<SyncInvitation>()
            .Where(invitation => invitation.ScopeId == scopeId && invitation.EndedAt == null)
            .ExecuteUpdateAsync(setters => setters.SetProperty(invitation => invitation.EndedAt, now), cancellationToken);

    private async Task<string?> ReadJoinRejectionAsync(
        Guid invitationId,
        Guid scopeId,
        SyncDataType root,
        int foreignScopeCount,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var invitation = await context
            .Set<SyncInvitation>()
            .Where(invitation => invitation.Id == invitationId)
            .Select(invitation => new { invitation.ExpiresAt, invitation.EndedAt })
            .SingleOrDefaultAsync(cancellationToken);
        if (invitation is null || invitation.EndedAt is not null)
        {
            return SyncMembershipRejection.InvitationNotFound;
        }

        if (invitation.ExpiresAt <= now)
        {
            return SyncMembershipRejection.InvitationExpired;
        }

        if (foreignScopeCount >= membershipOptions.MaxForeignScopesPerAccount)
        {
            return SyncMembershipRejection.MembershipLimitReached;
        }

        var memberCount = await context
            .Set<SyncMemberEntry>()
            .CountAsync(entry => entry.ScopeId == scopeId && entry.State == SyncMemberState.Active, cancellationToken);
        return memberCount >= registry.GetMaximumMembersPerScope(root) ? SyncMembershipRejection.ScopeFull : null;
    }

    private async Task<SyncMembershipResult> StoreResultAsync(
        ProcessedSyncCommand processedCommand,
        string? rejection,
        CancellationToken cancellationToken
    )
    {
        var status = rejection is null ? SyncResultStatus.Applied : SyncResultStatus.Rejected;
        SyncClaims.StoreResult(context, processedCommand, status, rejection, cause: null);
        await context.SaveChangesAsync(cancellationToken);
        return new SyncMembershipResult(status.Key, rejection, processedCommand.ScopeId);
    }

    private Task<bool> IsActiveMemberAsync(Guid accountId, Guid scopeId, CancellationToken cancellationToken) =>
        context
            .Set<SyncMemberEntry>()
            .AnyAsync(
                entry => entry.ScopeId == scopeId && entry.AccountId == accountId && entry.State == SyncMemberState.Active,
                cancellationToken
            );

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

        if (!(await accessSource.ReadAsync(accountId, cancellationToken)).MayShare)
        {
            return new SyncInvitationCreation(SyncMembershipRejection.AccountMayNotShare, Guid.Empty, default);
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
        if (scope is null || !registry.TryGetRoot(scope.Kind, out _) || !await IsActiveMemberAsync(accountId, scope.Id, cancellationToken))
        {
            return SyncMembershipRejection.ScopeNotFound;
        }

        return scope.OwnerAccountId == accountId ? null : SyncMembershipRejection.NotScopeOwner;
    }
}
