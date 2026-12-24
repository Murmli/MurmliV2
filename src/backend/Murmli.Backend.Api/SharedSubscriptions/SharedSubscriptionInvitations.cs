using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Membership;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionInvitations(
    MurmliDbContext context,
    SharedSubscriptionReader reader,
    SharedSubscriptionUnits units,
    AccountAccessReader accessReader,
    BillingSettingsReader settingsReader,
    TimeProvider timeProvider,
    ILogger<SharedSubscriptionInvitations> logger
)
{
    // The first invitation opens the shared subscription
    public async Task<(string? Rejection, SharedSubscriptionInvitation? Invitation)> CreateAsync(
        Guid accountId,
        byte[] secretHash,
        CancellationToken cancellationToken = default
    )
    {
        var lifetime = await settingsReader.GetAsync(BillingSettings.SharedSubscriptionInvitationLifetime, cancellationToken);
        var invitationId = Guid.NewGuid();
        var (rejection, invitation) = await units.ExecuteAsync<(string?, SharedSubscriptionInvitation?)>(
            async attemptCancellationToken =>
            {
                if (!await context.LockActiveAccountAsync(accountId, attemptCancellationToken))
                {
                    return (SyncMembershipRejection.AccountGone, null);
                }

                if (!await reader.IsPayerAsync(accountId, attemptCancellationToken))
                {
                    return (SharedSubscriptionRejection.NotPayer, null);
                }

                var shared = await context.LockSharedSubscriptionOfPayerAsync(accountId, attemptCancellationToken);
                if (shared is null)
                {
                    shared = new SharedSubscription { Id = Guid.NewGuid(), PayerAccountId = accountId };
                    context.Add(shared);
                    context.Add(
                        new SharedSubscriptionMember
                        {
                            Id = Guid.NewGuid(),
                            SharedSubscriptionId = shared.Id,
                            AccountId = accountId,
                        }
                    );
                }

                var added = new SharedSubscriptionInvitation
                {
                    Id = invitationId,
                    SharedSubscriptionId = shared.Id,
                    SecretHash = secretHash,
                    ExpiresAt = timeProvider.GetUtcNow() + lifetime,
                };
                context.Add(added);
                await context.SaveChangesAsync(attemptCancellationToken);
                return (null, added);
            },
            // A replay after an ambiguous commit would insert the same id again and fail on the primary key
            verifyCancellationToken =>
                context.Set<SharedSubscriptionInvitation>().AnyAsync(added => added.Id == invitationId, verifyCancellationToken),
            cancellationToken
        );
        if (invitation is not null)
        {
            LogInvitationCreated(invitation.Id, invitation.SharedSubscriptionId);
        }

        return (rejection, invitation);
    }

    // False for an account that is not the payer, an unknown or ended invitation changes nothing
    public async Task<bool> RevokeAsync(Guid accountId, Guid invitationId, CancellationToken cancellationToken = default)
    {
        if (!await reader.IsPayerAsync(accountId, cancellationToken))
        {
            return false;
        }

        await context
            .Set<SharedSubscriptionInvitation>()
            .Where(invitation =>
                invitation.Id == invitationId
                && context
                    .Set<SharedSubscription>()
                    .Any(shared => shared.Id == invitation.SharedSubscriptionId && shared.PayerAccountId == accountId)
            )
            .ExecuteUpdateAsync(setters => setters.SetProperty(invitation => invitation.IsRevoked, true), cancellationToken);
        return true;
    }

    public async Task<(string? Rejection, SharedSubscriptionPreviewResponse? Preview)> PreviewAsync(
        Guid accountId,
        byte[] secretHash,
        CancellationToken cancellationToken = default
    )
    {
        if (await FindAsync(secretHash, cancellationToken) is not { } invitation)
        {
            return (SyncMembershipRejection.InvitationNotFound, null);
        }

        var standing = await ReadStandingAsync(accountId, invitation.SharedSubscriptionId, cancellationToken);
        if (
            standing == SharedSubscriptionStanding.None
            && await ReadRejectionAsync(accountId, invitation, cancellationToken) is { } rejection
        )
        {
            return (rejection, null);
        }

        return await reader.ReadPayerNameAsync(invitation.SharedSubscriptionId, cancellationToken) is { } payerName
            ? (null, new SharedSubscriptionPreviewResponse(payerName, standing))
            : (SyncMembershipRejection.InvitationNotFound, null);
    }

    public Task<SharedSubscriptionInvitation?> FindAsync(byte[] secretHash, CancellationToken cancellationToken = default) =>
        context
            .Set<SharedSubscriptionInvitation>()
            .AsNoTracking()
            .SingleOrDefaultAsync(invitation => invitation.SecretHash == secretHash, cancellationToken);

    // Only within this shared subscription
    public async Task<string> ReadStandingAsync(Guid accountId, Guid sharedSubscriptionId, CancellationToken cancellationToken = default)
    {
        if (await reader.FindOfAccountAsync(accountId, cancellationToken) is { } shared && shared.Id == sharedSubscriptionId)
        {
            return shared.PayerAccountId == accountId ? SharedSubscriptionStanding.Payer : SharedSubscriptionStanding.Member;
        }

        var now = timeProvider.GetUtcNow();
        return
            await context
                .Set<SharedSubscriptionJoin>()
                .AnyAsync(
                    join =>
                        join.SharedSubscriptionId == sharedSubscriptionId
                        && join.AccountId == accountId
                        && join.State == SharedSubscriptionJoinState.Waiting
                        && join.EndsAt > now,
                    cancellationToken
                )
            ? SharedSubscriptionStanding.Waiting
            : SharedSubscriptionStanding.None;
    }

    public async Task<string?> ReadRejectionAsync(
        Guid accountId,
        SharedSubscriptionInvitation invitation,
        CancellationToken cancellationToken = default
    )
    {
        var payerAccountId = await context
            .Set<SharedSubscription>()
            .Where(shared => shared.Id == invitation.SharedSubscriptionId)
            .Select(shared => (Guid?)shared.PayerAccountId)
            .SingleOrDefaultAsync(cancellationToken);
        if (
            invitation.IsRevoked
            || payerAccountId is not { } payerId
            || !await accessReader.HasShareableSubscriptionAsync(payerId, cancellationToken)
        )
        {
            return SyncMembershipRejection.InvitationNotFound;
        }

        return invitation.ExpiresAt <= timeProvider.GetUtcNow()
            ? SyncMembershipRejection.InvitationExpired
            : await reader.ReadJoinRejectionAsync(accountId, invitation.SharedSubscriptionId, cancellationToken);
    }
}
