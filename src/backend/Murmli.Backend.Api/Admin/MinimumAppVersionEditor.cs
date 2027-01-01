using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Apps;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.Admin;

internal sealed partial class MinimumAppVersionEditor(
    MurmliDbContext context,
    DatabaseUnits units,
    TimeProvider timeProvider,
    ILogger<MinimumAppVersionEditor> logger
)
{
    public Task<List<MinimumAppVersionResponse>> GetAsync(CancellationToken cancellationToken = default) =>
        context
            .Set<MinimumAppVersion>()
            .OrderBy(minimum => minimum.Platform)
            .Select(minimum => new MinimumAppVersionResponse(
                minimum.Platform,
                minimum.Version,
                context
                    .Set<MinimumAppVersionChange>()
                    .Where(change => change.Platform == minimum.Platform)
                    .OrderByDescending(change => change.ChangedAt)
                    .ThenByDescending(change => change.Id)
                    .LeftJoin(
                        context.Users,
                        change => change.AccountId,
                        user => user.Id,
                        (change, user) =>
                            new MinimumAppVersionChangeResponse(
                                change.OldVersion,
                                change.NewVersion,
                                change.Reason,
                                change.ChangedAt.ToUnixTimeMilliseconds(),
                                user == null ? null : user.DisplayName
                            )
                    )
                    .ToList()
            ))
            .ToListAsync(cancellationToken);

    // The expected version is the text the person saw, also an unreadable one, so a change can repair it; null stands for none
    public async Task<MinimumAppVersionChangeStatus> ChangeAsync(
        AppPlatform platform,
        string? newVersion,
        string? expectedVersion,
        string reason,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var changeId = Guid.NewGuid();
        MinimumAppVersionChangeStatus status;
        try
        {
            status = await units.ExecuteAsync(
                attemptCancellationToken => ChangeInUnitAsync(changeId, platform.Key, newVersion, expectedVersion, reason, accountId, attemptCancellationToken),
                // A replay after an ambiguous commit would take its own change for that of someone else
                verifyCancellationToken => context.Set<MinimumAppVersionChange>().AnyAsync(change => change.Id == changeId, verifyCancellationToken),
                cancellationToken
            );
        }
        // Only out here: the insert may have gone out with the update that met nothing, a commit would keep it
        catch (DbUpdateConcurrencyException)
        {
            return MinimumAppVersionChangeStatus.Conflict;
        }

        if (status == MinimumAppVersionChangeStatus.Stored)
        {
            LogMinimumVersionChanged(platform.Key, expectedVersion, newVersion);
        }

        return status;
    }

    private async Task<MinimumAppVersionChangeStatus> ChangeInUnitAsync(
        Guid changeId,
        string platform,
        string? newVersion,
        string? expectedVersion,
        string reason,
        Guid accountId,
        CancellationToken cancellationToken
    )
    {
        if (!await context.LockActiveAccountForShareAsync(accountId, cancellationToken))
        {
            return MinimumAppVersionChangeStatus.AccountGone;
        }

        var minimum = await context.Set<MinimumAppVersion>().SingleAsync(entry => entry.Platform == platform, cancellationToken);
        if (minimum.Version != expectedVersion)
        {
            return MinimumAppVersionChangeStatus.Conflict;
        }

        minimum.Version = newVersion;
        context.Add(
            new MinimumAppVersionChange
            {
                Id = changeId,
                Platform = platform,
                AccountId = accountId,
                OldVersion = expectedVersion,
                NewVersion = newVersion,
                Reason = reason,
                ChangedAt = timeProvider.GetUtcNow(),
            }
        );
        await context.SaveChangesAsync(cancellationToken);
        return MinimumAppVersionChangeStatus.Stored;
    }
}
