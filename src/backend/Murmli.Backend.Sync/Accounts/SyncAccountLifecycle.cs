using System.Data;
using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Extensions;
using Murmli.Backend.Sync.Live;
using Murmli.Backend.Sync.Membership;
using Murmli.Backend.Sync.Processing;
using Murmli.Backend.Sync.Writing;
using Npgsql;

namespace Murmli.Backend.Sync.Accounts;

public sealed partial class SyncAccountLifecycle
{
    private readonly MurmliDbContext context;

    private readonly SyncDataTypeRegistry registry;

    private readonly SyncServerWriter writer;

    private readonly IEnumerable<ISyncAccountBootstrapContributor> bootstrapContributors;

    private readonly ISyncAccountNameContributor nameContributor;

    private readonly ISyncAccountAccessSource accessSource;

    private readonly TimeProvider timeProvider;

    private readonly IOptions<SyncOptions> options;

    private readonly string lockTimeout;

    private readonly ILogger<SyncAccountLifecycle> logger;

    internal SyncAccountLifecycle(
        MurmliDbContext context,
        SyncDataTypeRegistry registry,
        SyncServerWriter writer,
        IEnumerable<ISyncAccountBootstrapContributor> bootstrapContributors,
        ISyncAccountNameContributor nameContributor,
        ISyncAccountAccessSource accessSource,
        TimeProvider timeProvider,
        IOptions<SyncOptions> options,
        ILogger<SyncAccountLifecycle> logger
    )
    {
        this.context = context;
        this.registry = registry;
        this.writer = writer;
        this.bootstrapContributors = bootstrapContributors;
        this.nameContributor = nameContributor;
        this.accessSource = accessSource;
        this.timeProvider = timeProvider;
        this.options = options;
        lockTimeout = options.Value.GetLockTimeoutSetting();
        this.logger = logger;
    }

    private string? OwnerForeignKeyName =>
        context
            .Model.FindEntityType(typeof(SyncScope))!
            .GetForeignKeys()
            .Single(foreignKey => foreignKey.PrincipalEntityType.ClrType == typeof(User))
            .GetConstraintName();

    public Task MarkDeletingAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNowInMilliseconds();
        return context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => SetDeletionMarkerAsync(accountId, now, attemptCancellationToken),
                // A replay after an ambiguous commit finds the marker and changes nothing
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
    }

    public async Task DeleteOwnedScopesAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var scopeIds = await context
            .Set<SyncScope>()
            .Where(scope => scope.OwnerAccountId == accountId && scope.Kind != SyncScope.PersonalKind)
            .OrderBy(scope => scope.Id)
            .Select(scope => scope.Id)
            .ToListAsync(cancellationToken);
        var strategy = context.Database.CreateExecutionStrategy();
        foreach (var scopeId in scopeIds)
        {
            await strategy.ExecuteInTransactionAsync(
                attemptCancellationToken => DeleteOwnedScopeAsync(accountId, scopeId, attemptCancellationToken),
                // A replay after an ambiguous commit finds nothing left to delete
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
        }
    }

    public async Task EndMembershipsAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var strategy = context.Database.CreateExecutionStrategy();
        var scopeIds = await strategy.ExecuteInTransactionAsync(
            attemptCancellationToken => ReadMembershipScopeIdsAsync(accountId, attemptCancellationToken),
            // A replay after an ambiguous commit only reads again
            _ => Task.FromResult(false),
            IsolationLevel.ReadCommitted,
            cancellationToken
        );
        foreach (var scopeId in scopeIds)
        {
            await strategy.ExecuteInTransactionAsync(
                attemptCancellationToken => EndMembershipAsync(accountId, scopeId, attemptCancellationToken),
                // A replay after an ambiguous commit finds the entry ended or deleted and changes nothing
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
        }
    }

    public async Task EnsureDisplayNameAsync(Guid accountId, string fallbackName, CancellationToken cancellationToken = default)
    {
        var assigned = await context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => SetMissingDisplayNameAsync(accountId, fallbackName, attemptCancellationToken),
                // A replay after an ambiguous commit finds the name and changes nothing
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
        if (assigned)
        {
            await PropagateDisplayNameAsync(accountId, cancellationToken);
        }
    }

    public async Task<SyncDisplayNameChange> ChangeDisplayNameAsync(
        Guid accountId,
        string displayName,
        CancellationToken cancellationToken = default
    )
    {
        // Once the personal scope is committed, no later bootstrap can overwrite the profile written below
        if (await EnsurePersonalScopeAsync(accountId, cancellationToken) == SyncBootstrapResult.AccountGone)
        {
            return new SyncDisplayNameChange(SyncDisplayNameChangeStatus.AccountGone, NextChangeAt: null);
        }

        var now = timeProvider.GetUtcNowInMilliseconds();
        var change = await context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => SetDisplayNameAsync(accountId, displayName, now, attemptCancellationToken),
                // A replay after an ambiguous commit finds the name set and confirms it without counting again
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
        // Also after an unchanged name, so repeating a request finishes a propagation that failed partway
        if (change.Status is SyncDisplayNameChangeStatus.Changed or SyncDisplayNameChangeStatus.Confirmed)
        {
            await PropagateDisplayNameAsync(accountId, cancellationToken);
        }

        return change;
    }

    // Null if the account is being deleted or has no personal scope, which only comes into being together with its account status
    public Task<SyncAccountAccess?> RefreshAccountStatusAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => WriteLockedAccountStatusAsync(accountId, attemptCancellationToken),
                // A replay after an ambiguous commit finds the status up to date and changes nothing
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );

    internal async Task<SyncBootstrapResult> EnsurePersonalScopeAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var personalScopeId = Guid.NewGuid();
        var epoch = RandomNumberGenerator.GetInt32(int.MinValue, int.MaxValue);
        var now = timeProvider.GetUtcNowInMilliseconds();
        var bootstrapCommands = bootstrapContributors.SelectMany(contributor => contributor.CreateCommands(accountId)).ToList();
        try
        {
            var result = await context
                .Database.CreateExecutionStrategy()
                .ExecuteInTransactionAsync(
                    attemptCancellationToken =>
                        InsertPersonalScopeAsync(accountId, personalScopeId, epoch, now, bootstrapCommands, attemptCancellationToken),
                    // A replay after an ambiguous commit finds the scope and returns Existing
                    _ => Task.FromResult(false),
                    IsolationLevel.ReadCommitted,
                    cancellationToken
                );
            if (result == SyncBootstrapResult.Created)
            {
                LogAccountBootstrapped(personalScopeId);
            }

            return result;
        }
        catch (PostgresException exception)
            when (exception.SqlState == PostgresErrorCodes.ForeignKeyViolation && exception.ConstraintName == OwnerForeignKeyName)
        {
            return SyncBootstrapResult.AccountGone;
        }
        catch (SyncAccountGoneException)
        {
            // A root create of a contributor finds the deletion marker that committed after the personal scope insert
            return SyncBootstrapResult.AccountGone;
        }
    }

    internal Task<bool> UpdateMemberNameAsync(Guid accountId, Guid scopeId, CancellationToken cancellationToken = default) =>
        context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => RenameMemberEntryAsync(accountId, scopeId, attemptCancellationToken),
                // A replay after an ambiguous commit finds the entry renamed and changes nothing
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );

    private async Task<SyncBootstrapResult> InsertPersonalScopeAsync(
        Guid accountId,
        Guid personalScopeId,
        int epoch,
        DateTimeOffset now,
        IReadOnlyList<SyncServerCommand> bootstrapCommands,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        // ON CONFLICT infers the partial unique index only from a literal predicate
        var inserted = await context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO sync.scopes (id, kind, owner_account_id, version, epoch, tombstone_floor, created_at)
            SELECT {personalScopeId}, 'personal', u.id, 0, {epoch}, 0, {now}
            FROM identity.users u
            WHERE u.id = {accountId} AND u.deletion_started_at IS NULL
            ON CONFLICT (owner_account_id) WHERE kind = 'personal' DO NOTHING
            """,
            cancellationToken
        );
        if (inserted == 1)
        {
            foreach (var command in bootstrapCommands)
            {
                await writer.WriteInCurrentTransactionAsync(command, cancellationToken);
            }

            await WriteAccountProfileAsync(accountId, personalScopeId, cancellationToken);
            await WriteAccountStatusAsync(accountId, cancellationToken);
            return SyncBootstrapResult.Created;
        }

        return await context
            .Set<SyncScope>()
            .AnyAsync(scope => scope.OwnerAccountId == accountId && scope.Kind == SyncScope.PersonalKind, cancellationToken)
            ? SyncBootstrapResult.Existing
            : SyncBootstrapResult.AccountGone;
    }

    private async Task SetDeletionMarkerAsync(Guid accountId, DateTimeOffset now, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        // Root creates read the marker after taking this lock, so none adds a scope once it is set
        await context.LockPersonalScopeAsync(accountId, cancellationToken);
        var marked = await context
            .Users.Where(user => user.Id == accountId && user.DeletionStartedAt == null)
            .ExecuteUpdateAsync(setters => setters.SetProperty(user => user.DeletionStartedAt, now), cancellationToken);
        if (marked > 0)
        {
            await SyncLiveNotifications.NotifyAccountGoneAsync(context, accountId, cancellationToken);
        }
    }

    private async Task DeleteOwnedScopeAsync(Guid accountId, Guid scopeId, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        // An accepted ownership offer can have moved the scope to another account since it was listed
        if (await context.LockScopeAsync(scopeId, cancellationToken) is not { } scope || scope.OwnerAccountId != accountId)
        {
            return;
        }

        var memberAccountIds = await SyncLiveNotifications.ReadVisibleAccountIdsAsync(context, scope, cancellationToken);
        await SyncLiveNotifications.NotifyAsync(context, memberAccountIds, originAccountId: null, originDeviceId: null, cancellationToken);
        await context.Set<SyncScope>().Where(target => target.Id == scope.Id).ExecuteDeleteAsync(cancellationToken);
    }

    private async Task<List<Guid>> ReadMembershipScopeIdsAsync(Guid accountId, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        // A join holds this lock from reading the deletion marker until its commit, so every join that missed the marker has committed its entry
        await context.LockPersonalScopeAsync(accountId, cancellationToken);
        return await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.AccountId == accountId)
            .OrderBy(entry => entry.ScopeId)
            .Select(entry => entry.ScopeId)
            .ToListAsync(cancellationToken);
    }

    private async Task EndMembershipAsync(Guid accountId, Guid scopeId, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        if (await context.LockScopeAsync(scopeId, cancellationToken) is not { } scope)
        {
            return;
        }

        var memberEntry = await context
            .Set<SyncMemberEntry>()
            .Where(entry => entry.ScopeId == scopeId && entry.AccountId == accountId)
            .Select(entry => new { entry.Id, IsActive = entry.State == SyncMemberState.Active })
            .SingleOrDefaultAsync(cancellationToken);
        if (memberEntry is null)
        {
            return;
        }

        var changedCount = memberEntry.IsActive
            ? await SyncMemberEntries.EndAsync(context, registry, scope, [memberEntry.Id], cancellationToken)
            : await SyncMemberEntries.DeleteUnreferencedFormerAsync(context, registry, scope, [memberEntry.Id], cancellationToken);
        if (changedCount > 0)
        {
            scope.Version++;
            // The deleting account's devices sync once more, get account-gone and stop
            await SyncLiveNotifications.NotifyAsync(
                context,
                [.. await SyncLiveNotifications.ReadVisibleAccountIdsAsync(context, scope, cancellationToken), accountId],
                originAccountId: null,
                originDeviceId: null,
                cancellationToken
            );
            await context.SaveChangesAsync(cancellationToken);
        }
    }

    private async Task<bool> SetMissingDisplayNameAsync(Guid accountId, string displayName, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        var personalScope = await context.LockPersonalScopeAsync(accountId, cancellationToken);
        // The condition lets only the first of concurrent calls write
        var updated = await context
            .Users.Where(user => user.Id == accountId && user.DisplayName == null && user.DeletionStartedAt == null)
            .ExecuteUpdateAsync(setters => setters.SetProperty(user => user.DisplayName, displayName), cancellationToken);
        if (updated == 0)
        {
            return false;
        }

        if (personalScope is not null)
        {
            await WriteAppliedAccountProfileAsync(accountId, personalScope.Id, cancellationToken);
        }

        return true;
    }

    private async Task<SyncDisplayNameChange> SetDisplayNameAsync(
        Guid accountId,
        string displayName,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        var personalScope = await context.LockPersonalScopeAsync(accountId, cancellationToken);
        var account = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => new
            {
                user.DeletionStartedAt,
                user.DisplayName,
                user.DisplayNameConfirmedAt,
                user.DisplayNameChangedOn,
                user.DisplayNameChangeCount,
            })
            .SingleOrDefaultAsync(cancellationToken);
        if (personalScope is null || account is null || account.DeletionStartedAt is not null)
        {
            return new SyncDisplayNameChange(SyncDisplayNameChangeStatus.AccountGone, NextChangeAt: null);
        }

        SyncDisplayNameChangeStatus status;
        if (string.Equals(account.DisplayName, displayName, StringComparison.Ordinal))
        {
            if (account.DisplayNameConfirmedAt is not null)
            {
                return new SyncDisplayNameChange(SyncDisplayNameChangeStatus.Confirmed, NextChangeAt: null);
            }

            await context
                .Users.Where(user => user.Id == accountId)
                .ExecuteUpdateAsync(setters => setters.SetProperty(user => user.DisplayNameConfirmedAt, now), cancellationToken);
            status = SyncDisplayNameChangeStatus.Confirmed;
        }
        else
        {
            // Only for another name: a locked account must still get past the step of the app that confirms the first one
            if ((await accessSource.ReadAsync(accountId, cancellationToken)).IsLocked)
            {
                return new SyncDisplayNameChange(SyncDisplayNameChangeStatus.AccountLocked, NextChangeAt: null);
            }

            var today = DateOnly.FromDateTime(now.UtcDateTime);
            // now is read before the lock, so a concurrent change may already have counted on the next day
            var changeDay = account.DisplayNameChangedOn is { } changedOn && changedOn > today ? changedOn : today;
            var changeCount = account.DisplayNameChangedOn == changeDay ? account.DisplayNameChangeCount ?? 0 : 0;
            if (changeCount >= options.Value.MaxDisplayNameChangesPerDay)
            {
                return new SyncDisplayNameChange(
                    SyncDisplayNameChangeStatus.LimitReached,
                    new DateTimeOffset(changeDay.AddDays(1), TimeOnly.MinValue, TimeSpan.Zero)
                );
            }

            await context
                .Users.Where(user => user.Id == accountId)
                .ExecuteUpdateAsync(
                    setters =>
                        setters
                            .SetProperty(user => user.DisplayName, displayName)
                            .SetProperty(user => user.DisplayNameConfirmedAt, account.DisplayNameConfirmedAt ?? now)
                            .SetProperty(user => user.DisplayNameChangedOn, changeDay)
                            .SetProperty(user => user.DisplayNameChangeCount, changeCount + 1),
                    cancellationToken
                );
            status = SyncDisplayNameChangeStatus.Changed;
        }

        await WriteAppliedAccountProfileAsync(accountId, personalScope.Id, cancellationToken);
        return new SyncDisplayNameChange(status, NextChangeAt: null);
    }

    private async Task WriteAppliedAccountProfileAsync(Guid accountId, Guid personalScopeId, CancellationToken cancellationToken)
    {
        if ((await WriteAccountProfileAsync(accountId, personalScopeId, cancellationToken))?.Status != SyncResultStatus.Applied)
        {
            throw new InvalidOperationException("The account profile command was not applied.");
        }
    }

    private async Task<SyncCommandOutcome?> WriteAccountProfileAsync(Guid accountId, Guid personalScopeId, CancellationToken cancellationToken)
    {
        var account = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => new { user.DisplayName, user.DisplayNameConfirmedAt })
            .SingleAsync(cancellationToken);
        return account.DisplayName is null
            ? null
            : await writer.WriteInCurrentTransactionAsync(
                nameContributor.CreateCommand(
                    new SyncAccountName(accountId, personalScopeId, account.DisplayName, account.DisplayNameConfirmedAt is not null)
                ),
                cancellationToken
            );
    }

    private async Task<SyncAccountAccess?> WriteLockedAccountStatusAsync(Guid accountId, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        // Reading the deletion marker after the lock keeps this unit from ever waiting for the deletion of the account, which waits for the scope
        return
            await context.LockPersonalScopeAsync(accountId, cancellationToken) is not null
            && await context.Users.AnyAsync(user => user.Id == accountId && user.DeletionStartedAt == null, cancellationToken)
            ? await WriteAccountStatusAsync(accountId, cancellationToken)
            : null;
    }

    // Read under the lock of the personal scope: of several concurrent writes the last one has seen the newest state
    private async Task<SyncAccountAccess> WriteAccountStatusAsync(Guid accountId, CancellationToken cancellationToken)
    {
        var access = await accessSource.ReadAsync(accountId, cancellationToken);
        if (
            access.StatusCommand is { } command
            && (await writer.WriteInCurrentTransactionAsync(command, cancellationToken)).Status != SyncResultStatus.Applied
        )
        {
            throw new InvalidOperationException("The account status command was not applied.");
        }

        return access;
    }

    private async Task PropagateDisplayNameAsync(Guid accountId, CancellationToken cancellationToken)
    {
        var scopeIds = await context
            .Set<SyncMemberEntry>()
            .Where(entry =>
                entry.AccountId == accountId
                && entry.State == SyncMemberState.Active
                && context.Users.Any(user => user.Id == accountId && user.DisplayName != null && user.DisplayName != entry.Name)
            )
            .OrderBy(entry => entry.ScopeId)
            .Select(entry => entry.ScopeId)
            .ToListAsync(cancellationToken);
        foreach (var scopeId in scopeIds)
        {
            await UpdateMemberNameAsync(accountId, scopeId, cancellationToken);
        }
    }

    private async Task<bool> RenameMemberEntryAsync(Guid accountId, Guid scopeId, CancellationToken cancellationToken)
    {
        context.PrepareSyncUnitAttempt();
        await context.SetLockTimeoutAsync(lockTimeout, cancellationToken);
        await context.LockPersonalScopeAsync(accountId, cancellationToken);
        var displayName = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => user.DisplayName)
            .SingleOrDefaultAsync(cancellationToken);
        if (displayName is null || await context.LockScopeAsync(scopeId, cancellationToken) is not { } scope)
        {
            return false;
        }

        var renamed = await context
            .Set<SyncMemberEntry>()
            .Where(entry =>
                entry.ScopeId == scopeId && entry.AccountId == accountId && entry.State == SyncMemberState.Active && entry.Name != displayName
            )
            .ExecuteUpdateAsync(setters => setters.SetProperty(entry => entry.Name, displayName), cancellationToken);
        if (renamed == 0)
        {
            return false;
        }

        scope.Version++;
        await SyncLiveNotifications.NotifyAsync(
            context,
            await SyncLiveNotifications.ReadVisibleAccountIdsAsync(context, scope, cancellationToken),
            originAccountId: null,
            originDeviceId: null,
            cancellationToken
        );
        await context.SaveChangesAsync(cancellationToken);
        return true;
    }
}
