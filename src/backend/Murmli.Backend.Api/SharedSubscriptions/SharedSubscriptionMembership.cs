using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Membership;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionMembership(
    MurmliDbContext context,
    SharedSubscriptionInvitations invitations,
    SyncOperationRunner operationRunner,
    BillingSettingsReader settingsReader,
    TimeProvider timeProvider,
    ILogger<SharedSubscriptionMembership> logger
)
{
    private const string RequestJoinKind = "requestSharedSubscriptionJoin";

    private const string WithdrawJoinKind = "withdrawSharedSubscriptionJoin";

    public async Task<string?> RequestJoinAsync(
        Guid accountId,
        Guid operationId,
        byte[] secretHash,
        CancellationToken cancellationToken = default
    )
    {
        // Before the invitation lookup, so a repetition gets its first outcome even after the invitation is gone
        if (await operationRunner.FindResultAsync(accountId, operationId, RequestJoinKind, cancellationToken) is { } stored)
        {
            return Complete(RequestJoinKind, invitationId: null, joinId: null, stored);
        }

        if (await invitations.FindAsync(secretHash, cancellationToken) is not { } invitation)
        {
            return Complete(
                RequestJoinKind,
                invitationId: null,
                joinId: null,
                new SyncOperationResult(SyncMembershipRejection.InvitationNotFound, IsRepetition: false)
            );
        }

        var lifetime = await settingsReader.GetAsync(BillingSettings.SharedSubscriptionJoinLifetime, cancellationToken);
        return await RunAsync(
            new SyncOperation(accountId, operationId, RequestJoinKind, invitation.Id, invitation.Id, timeProvider.GetUtcNow()),
            invitation.Id,
            joinId: null,
            async attemptCancellationToken =>
            {
                if (!await context.LockActiveAccountAsync(accountId, attemptCancellationToken))
                {
                    return SyncMembershipRejection.AccountGone;
                }

                if (await context.LockSharedSubscriptionAsync(invitation.SharedSubscriptionId, attemptCancellationToken) is not { } shared)
                {
                    return SyncMembershipRejection.InvitationNotFound;
                }

                if (await invitations.ReadStandingAsync(accountId, shared.Id, attemptCancellationToken) != SharedSubscriptionStanding.None)
                {
                    return null;
                }

                // Read again, a revocation may have been committed in between
                if (await invitations.FindAsync(secretHash, attemptCancellationToken) is not { } currentInvitation)
                {
                    return SyncMembershipRejection.InvitationNotFound;
                }

                if (await invitations.ReadRejectionAsync(accountId, currentInvitation, attemptCancellationToken) is { } rejection)
                {
                    return rejection;
                }

                // One join per person and shared subscription, a new one replaces what became of the last one
                await context
                    .Set<SharedSubscriptionJoin>()
                    .Where(join => join.SharedSubscriptionId == shared.Id && join.AccountId == accountId)
                    .ExecuteDeleteAsync(attemptCancellationToken);
                context.Add(
                    new SharedSubscriptionJoin
                    {
                        Id = Guid.NewGuid(),
                        SharedSubscriptionId = shared.Id,
                        AccountId = accountId,
                        EndsAt = timeProvider.GetUtcNow() + lifetime,
                    }
                );
                return null;
            },
            cancellationToken
        );
    }

    public Task<string?> WithdrawJoinAsync(Guid accountId, Guid operationId, Guid joinId, CancellationToken cancellationToken = default) =>
        RunAsync(
            new SyncOperation(accountId, operationId, WithdrawJoinKind, joinId, joinId, timeProvider.GetUtcNow()),
            invitationId: null,
            joinId,
            async attemptCancellationToken =>
            {
                var now = timeProvider.GetUtcNow();
                return
                    await context
                        .Set<SharedSubscriptionJoin>()
                        .Where(join =>
                            join.Id == joinId
                            && join.AccountId == accountId
                            // Without its shared subscription the join has expired
                            && join.SharedSubscriptionId != null
                            && join.State == SharedSubscriptionJoinState.Waiting
                            && join.EndsAt > now
                        )
                        .ExecuteUpdateAsync(
                            setters => setters.SetProperty(join => join.State, SharedSubscriptionJoinState.Withdrawn).SetProperty(join => join.EndsAt, now),
                            attemptCancellationToken
                        ) > 0
                    ? null
                    : SharedSubscriptionRejection.JoinNotOpen;
            },
            cancellationToken
        );

    private async Task<string?> RunAsync(
        SyncOperation operation,
        Guid? invitationId,
        Guid? joinId,
        Func<CancellationToken, Task<string?>> applyAsync,
        CancellationToken cancellationToken
    ) => Complete(operation.Kind, invitationId, joinId, await operationRunner.RunAsync(operation, applyAsync, cancellationToken));

    private string? Complete(string kind, Guid? invitationId, Guid? joinId, SyncOperationResult result)
    {
        if (!result.IsRepetition)
        {
            LogOperationCompleted(kind, invitationId, joinId, result.Rejection);
        }

        return result.Rejection;
    }
}
