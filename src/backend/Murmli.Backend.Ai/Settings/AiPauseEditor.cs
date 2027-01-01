using System.Data;
using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Ai.Settings;

public sealed partial class AiPauseEditor(
    MurmliDbContext context,
    TimeProvider timeProvider,
    IOptions<SyncOptions> options,
    ILogger<AiPauseEditor> logger
)
{
    private readonly string lockTimeout = string.Create(CultureInfo.InvariantCulture, $"{(long)options.Value.LockTimeout.TotalMilliseconds}ms");

    public Task<AiPauseOverview> GetAsync(CancellationToken cancellationToken = default) =>
        context
            .Set<AiPause>()
            .Select(pause => new AiPauseOverview(
                pause.IsPaused,
                context
                    .Set<AiPauseChange>()
                    .OrderByDescending(change => change.ChangedAt)
                    .ThenByDescending(change => change.Id)
                    .LeftJoin(
                        context.Users,
                        change => change.AccountId,
                        user => user.Id,
                        (change, user) =>
                            new AiPauseChangeInfo(change.IsPaused, change.Reason, change.ChangedAt, user == null ? null : user.DisplayName)
                    )
                    .ToList()
            ))
            .SingleAsync(cancellationToken);

    public async Task<AiSettingsChangeStatus> ChangeAsync(
        bool isPaused,
        string reason,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var changeId = Guid.NewGuid();
        AiSettingsChangeStatus status;
        try
        {
            status = await context
                .Database.CreateExecutionStrategy()
                .ExecuteInTransactionAsync(
                    attemptCancellationToken => ChangeInUnitAsync(changeId, isPaused, reason, accountId, attemptCancellationToken),
                    // A replay after an ambiguous commit would take its own change for that of someone else
                    verifyCancellationToken => context.Set<AiPauseChange>().AnyAsync(change => change.Id == changeId, verifyCancellationToken),
                    IsolationLevel.ReadCommitted,
                    cancellationToken
                );
        }
        // Only out here: the insert may have gone out with the update that met nothing, a commit would keep it
        catch (DbUpdateConcurrencyException)
        {
            return AiSettingsChangeStatus.Conflict;
        }

        if (status == AiSettingsChangeStatus.Stored)
        {
            LogPauseChanged(isPaused);
        }

        return status;
    }

    private async Task<AiSettingsChangeStatus> ChangeInUnitAsync(
        Guid changeId,
        bool isPaused,
        string reason,
        Guid accountId,
        CancellationToken cancellationToken
    )
    {
        context.ChangeTracker.Clear();
        context.Database.AutoSavepointsEnabled = false;
        await context.Database.ExecuteSqlAsync($"SELECT set_config('lock_timeout', {lockTimeout}, true)", cancellationToken);
        if (!await LockActiveAccountAsync(accountId, cancellationToken))
        {
            return AiSettingsChangeStatus.AccountGone;
        }

        var pause = await context.Set<AiPause>().SingleAsync(cancellationToken);
        if (pause.IsPaused == isPaused)
        {
            return AiSettingsChangeStatus.Conflict;
        }

        pause.IsPaused = isPaused;
        context.Add(
            new AiPauseChange
            {
                Id = changeId,
                AccountId = accountId,
                IsPaused = isPaused,
                Reason = reason,
                ChangedAt = timeProvider.GetUtcNow(),
            }
        );
        await context.SaveChangesAsync(cancellationToken);
        return AiSettingsChangeStatus.Stored;
    }

    // Holds back the mark of an account deletion until the unit has ended
    private async Task<bool> LockActiveAccountAsync(Guid accountId, CancellationToken cancellationToken) =>
        (
            await context
                .Database.SqlQuery<Guid>(
                    $"SELECT id AS \"Value\" FROM identity.users WHERE id = {accountId} AND deletion_started_at IS NULL FOR SHARE"
                )
                .ToListAsync(cancellationToken)
        ).Count > 0;
}
