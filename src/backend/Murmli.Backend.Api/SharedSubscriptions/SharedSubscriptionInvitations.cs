using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Membership;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed partial class SharedSubscriptionInvitations(
    MurmliDbContext context,
    SharedSubscriptionReader reader,
    DatabaseUnits units,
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

                if (await accessReader.IsLockedAsync(accountId, attemptCancellationToken))
                {
                    return (SyncMembershipRejection.AccountLocked, null);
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
        var payer = await context
            .Set<SharedSubscription>()
            .Where(shared => shared.Id == invitation.SharedSubscriptionId)
            .Join(context.Users, shared => shared.PayerAccountId, user => user.Id, (_, user) => new { user.Id, Name = user.DisplayName ?? "" })
            .SingleOrDefaultAsync(cancellationToken);
        if (payer is null)
        {
            return (SyncMembershipRejection.InvitationNotFound, null);
        }

        if (standing == SharedSubscriptionStanding.None)
        {
            if (await ReadRejectionAsync(accountId, payer.Id, invitation, cancellationToken) is { } rejection)
            {
                return (rejection, null);
            }

            // Checked last: without a lock the payer may revoke the invitation after the first statement
            if (await FindAsync(secretHash, cancellationToken) is not { IsRevoked: false })
            {
                return (SyncMembershipRejection.InvitationNotFound, null);
            }
        }

        return (null, new SharedSubscriptionPreviewResponse(payer.Name, standing));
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

        return
            await context
                .Set<SharedSubscriptionJoin>()
                .Where(join => join.SharedSubscriptionId == sharedSubscriptionId && join.AccountId == accountId)
                .WhereOpen(timeProvider.GetUtcNow())
                .AnyAsync(cancellationToken)
            ? SharedSubscriptionStanding.Waiting
            : SharedSubscriptionStanding.None;
    }

    public async Task<string?> ReadRejectionAsync(
        Guid accountId,
        Guid payerAccountId,
        SharedSubscriptionInvitation invitation,
        CancellationToken cancellationToken = default
    )
    {
        if (invitation.IsRevoked || !await accessReader.HasShareableSubscriptionAsync(payerAccountId, cancellationToken))
        {
            return SyncMembershipRejection.InvitationNotFound;
        }

        return invitation.ExpiresAt <= timeProvider.GetUtcNow()
            ? SyncMembershipRejection.InvitationExpired
            : await reader.ReadJoinRejectionAsync(accountId, invitation.SharedSubscriptionId, cancellationToken);
    }
}
