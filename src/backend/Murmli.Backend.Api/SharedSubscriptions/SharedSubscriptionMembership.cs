using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Membership;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionMembership(
    MurmliDbContext context,
    SharedSubscriptionReader reader,
    SharedSubscriptionInvitations invitations,
    SyncOperationRunner operationRunner,
    BillingSettingsReader settingsReader,
    CreditLedger creditLedger,
    TimeProvider timeProvider,
    ILogger<SharedSubscriptionMembership> logger
)
{
    private const string RequestJoinKind = "requestSharedSubscriptionJoin";

    private const string WithdrawJoinKind = "withdrawSharedSubscriptionJoin";

    private const string ApproveJoinKind = "approveSharedSubscriptionJoin";

    private const string DeclineJoinKind = "declineSharedSubscriptionJoin";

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
                await TryEndJoinAsync(
                    context.Set<SharedSubscriptionJoin>().Where(join => join.Id == joinId && join.AccountId == accountId),
                    SharedSubscriptionJoinState.Withdrawn,
                    attemptCancellationToken
                )
                    ? null
                    : SharedSubscriptionRejection.JoinNotOpen,
            cancellationToken
        );

    public Task<string?> ApproveJoinAsync(
        Guid payerAccountId,
        Guid operationId,
        Guid joinId,
        CancellationToken cancellationToken = default
    ) =>
        RunAsync(
            new SyncOperation(payerAccountId, operationId, ApproveJoinKind, joinId, joinId, timeProvider.GetUtcNow()),
            invitationId: null,
            joinId,
            async attemptCancellationToken =>
            {
                // The account of a join never changes, so it can be read before the locks. Locking it also holds back an approval by another payer
                var joiningAccountId = await JoinsOf(payerAccountId)
                    .Where(join => join.Id == joinId)
                    .Select(join => (Guid?)join.AccountId)
                    .SingleOrDefaultAsync(attemptCancellationToken);
                var isActive = joiningAccountId is { } accountId && await context.LockActiveAccountAsync(accountId, attemptCancellationToken);
                var shared = await context.LockSharedSubscriptionOfPayerAsync(payerAccountId, attemptCancellationToken);
                if (!await reader.IsPayerAsync(payerAccountId, attemptCancellationToken))
                {
                    return SharedSubscriptionRejection.NotPayer;
                }

                var openJoin = OpenOf(JoinsOf(payerAccountId).Where(join => join.Id == joinId));
                if (!isActive || shared is null || !await openJoin.AnyAsync(attemptCancellationToken))
                {
                    return SharedSubscriptionRejection.JoinNotOpen;
                }

                // The join stays open, the payer can try again once the reason is gone
                if (await reader.ReadJoinRejectionAsync(joiningAccountId!.Value, shared.Id, attemptCancellationToken) is { } rejection)
                {
                    return rejection;
                }

                // A withdrawal may have been committed since the check
                if (!await TryEndJoinAsync(openJoin, SharedSubscriptionJoinState.Approved, attemptCancellationToken))
                {
                    return SharedSubscriptionRejection.JoinNotOpen;
                }

                context.Add(
                    new SharedSubscriptionMember
                    {
                        Id = Guid.NewGuid(),
                        SharedSubscriptionId = shared.Id,
                        AccountId = joiningAccountId.Value,
                    }
                );
                await creditLedger.MarkAccessChangedAsync([joiningAccountId.Value], attemptCancellationToken);
                return null;
            },
            cancellationToken
        );

    public Task<string?> DeclineJoinAsync(
        Guid payerAccountId,
        Guid operationId,
        Guid joinId,
        CancellationToken cancellationToken = default
    ) =>
        RunAsync(
            new SyncOperation(payerAccountId, operationId, DeclineJoinKind, joinId, joinId, timeProvider.GetUtcNow()),
            invitationId: null,
            joinId,
            async attemptCancellationToken =>
            {
                if (!await reader.IsPayerAsync(payerAccountId, attemptCancellationToken))
                {
                    return SharedSubscriptionRejection.NotPayer;
                }

                return
                    await TryEndJoinAsync(
                        JoinsOf(payerAccountId).Where(join => join.Id == joinId),
                        SharedSubscriptionJoinState.Declined,
                        attemptCancellationToken
                    )
                    ? null
                    : SharedSubscriptionRejection.JoinNotOpen;
            },
            cancellationToken
        );

    private IQueryable<SharedSubscriptionJoin> JoinsOf(Guid payerAccountId) =>
        context
            .Set<SharedSubscriptionJoin>()
            .Where(join =>
                context.Set<SharedSubscription>().Any(shared => shared.Id == join.SharedSubscriptionId && shared.PayerAccountId == payerAccountId)
            );

    private IQueryable<SharedSubscriptionJoin> OpenOf(IQueryable<SharedSubscriptionJoin> joins)
    {
        var now = timeProvider.GetUtcNow();
        return joins.Where(join =>
            // Without its shared subscription the join has expired
            join.SharedSubscriptionId != null
            && join.State == SharedSubscriptionJoinState.Waiting
            && join.EndsAt > now
        );
    }

    private async Task<bool> TryEndJoinAsync(
        IQueryable<SharedSubscriptionJoin> joins,
        SharedSubscriptionJoinState state,
        CancellationToken cancellationToken
    )
    {
        var now = timeProvider.GetUtcNow();
        return await OpenOf(joins)
                .ExecuteUpdateAsync(setters => setters.SetProperty(join => join.State, state).SetProperty(join => join.EndsAt, now), cancellationToken)
            > 0;
    }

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
