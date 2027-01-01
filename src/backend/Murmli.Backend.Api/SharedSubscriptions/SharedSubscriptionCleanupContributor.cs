using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Extensions;
using Murmli.Backend.Sync.Cleanup;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionCleanupContributor(
    MurmliDbContext context,
    DatabaseUnits units,
    IOptions<SyncOptions> options,
    ILogger<SharedSubscriptionCleanupContributor> logger
) : ISyncCleanupContributor
{
    public string Name => "shared_subscriptions";

    public async Task RunAsync(SyncCleanupContext cleanupContext, CancellationToken cancellationToken = default)
    {
        var expiredJoinIds = await context
            .Set<SharedSubscriptionJoin>()
            .Where(join => join.State == SharedSubscriptionJoinState.Waiting && join.EndsAt <= cleanupContext.Now)
            .Select(join => join.Id)
            .ToListAsync(cancellationToken);
        foreach (var joinId in expiredJoinIds)
        {
            if (
                await ExecuteUnlessLockedAsync(
                    attemptCancellationToken =>
                        context
                            .Set<SharedSubscriptionJoin>()
                            .Where(join => join.Id == joinId && join.State == SharedSubscriptionJoinState.Waiting)
                            .ExecuteUpdateAsync(
                                setters => setters.SetProperty(join => join.State, SharedSubscriptionJoinState.Expired),
                                attemptCancellationToken
                            ),
                    cancellationToken
                ) > 0
            )
            {
                LogJoinExpired(joinId);
            }
        }

        var invitationCutoff = cleanupContext.Now - options.Value.Membership.EndedInvitationRetention;
        cleanupContext.AddRemovedRecords(
            await ExecuteUnlessLockedAsync(
                attemptCancellationToken =>
                    context
                        .Set<SharedSubscriptionInvitation>()
                        .Where(invitation => invitation.ExpiresAt < invitationCutoff)
                        .ExecuteDeleteAsync(attemptCancellationToken),
                cancellationToken
            )
        );
        // As long as the stored results of operations
        var cutoff = cleanupContext.Now - options.Value.Retention - options.Value.Cleanup.SafetyMargin;
        cleanupContext.AddRemovedRecords(
            await ExecuteUnlessLockedAsync(
                attemptCancellationToken =>
                    context.Set<SharedSubscriptionJoin>().Where(join => join.EndsAt < cutoff).ExecuteDeleteAsync(attemptCancellationToken),
                cancellationToken
            )
        );
        cleanupContext.AddRemovedRecords(
            await ExecuteUnlessLockedAsync(
                attemptCancellationToken =>
                    context.Set<ScopeOffer>().Where(offer => offer.ExpiresAt < cutoff).ExecuteDeleteAsync(attemptCancellationToken),
                cancellationToken
            )
        );
    }

    private async Task<int> ExecuteUnlessLockedAsync(Func<CancellationToken, Task<int>> executeAsync, CancellationToken cancellationToken)
    {
        try
        {
            // A replay after an ambiguous commit only finds the rows the first attempt left
            return await units.ExecuteAsync(executeAsync, _ => Task.FromResult(false), cancellationToken);
        }
        catch (Exception exception) when (exception.IsLockTimeout())
        {
            // The next run tries these rows again
            return 0;
        }
    }
}
