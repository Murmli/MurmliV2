using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.Membership;
using Murmli.Backend.Sync.Operations;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed class SharedSubscriptionOffers(
    MurmliDbContext context,
    SharedSubscriptionReader reader,
    SyncMembership syncMembership,
    SyncOperationRunner operationRunner,
    ISyncAccountAccessSource accessSource,
    BillingSettingsReader settingsReader,
    TimeProvider timeProvider
)
{
    private const string OfferScopeKind = "offerScopeToSharedSubscription";

    private const string DeclineOfferKind = "declineScopeOffer";

    public async Task<(string? Rejection, ScopeOfferingResponse? Offering)> OfferAsync(
        Guid accountId,
        Guid operationId,
        Guid scopeId,
        CancellationToken cancellationToken = default
    )
    {
        var lifetime = await settingsReader.GetAsync(BillingSettings.SharedSubscriptionInvitationLifetime, cancellationToken);
        var result = await syncMembership.RunOwnerOperationAsync(
            accountId,
            operationId,
            OfferScopeKind,
            scopeId,
            attemptCancellationToken => ReplaceOffersAsync(accountId, scopeId, timeProvider.GetUtcNow() + lifetime, attemptCancellationToken),
            cancellationToken
        );
        if (result.Reason is { } rejection)
        {
            return (rejection, null);
        }

        if (!await reader.IsPayerAsync(accountId, cancellationToken))
        {
            return (null, new ScopeOfferingResponse(null));
        }

        var recipients = await reader.ReadPersonsAsync(RecipientsInSharedSubscriptionOf(accountId, scopeId), cancellationToken);
        return (null, new ScopeOfferingResponse([.. recipients.Select(person => new SharedSubscriptionMemberResponse(person.MemberId, person.Name))]));
    }

    public async Task<string?> AcceptAsync(Guid accountId, Guid operationId, Guid scopeId, CancellationToken cancellationToken = default)
    {
        var result = await syncMembership.JoinByOfferAsync(
            accountId,
            operationId,
            scopeId,
            async (limitRejection, attemptCancellationToken) =>
            {
                // The offer stays open when a limit rejects the join, so the person can make room and accept again
                var isOpen = limitRejection is null
                    ? await TryAnswerAsync(accountId, scopeId, ScopeOfferAnswer.Accepted, attemptCancellationToken)
                    : await OpenOffersOf(accountId, scopeId).AnyAsync(attemptCancellationToken);
                return isOpen ? limitRejection : SharedSubscriptionRejection.OfferNotOpen;
            },
            cancellationToken
        );
        // A deleted list takes its offers with it
        return result.Reason == SyncMembershipRejection.InvitationNotFound ? SharedSubscriptionRejection.OfferNotOpen : result.Reason;
    }

    public async Task<string?> DeclineAsync(Guid accountId, Guid operationId, Guid scopeId, CancellationToken cancellationToken = default) =>
        (
            await operationRunner.RunAsync(
                new SyncOperation(accountId, operationId, DeclineOfferKind, scopeId, scopeId, timeProvider.GetUtcNow()),
                async attemptCancellationToken =>
                    await TryAnswerAsync(accountId, scopeId, ScopeOfferAnswer.Declined, attemptCancellationToken)
                        ? null
                        : SharedSubscriptionRejection.OfferNotOpen,
                cancellationToken
            )
        ).Rejection;

    private async Task<string?> ReplaceOffersAsync(Guid accountId, Guid scopeId, DateTimeOffset expiresAt, CancellationToken cancellationToken)
    {
        if (!(await accessSource.ReadAsync(accountId, cancellationToken)).MayShare)
        {
            return SyncMembershipRejection.AccountMayNotShare;
        }

        if (
            await reader.FindOfAccountAsync(accountId, cancellationToken) is not { } found
            || await context.LockSharedSubscriptionAsync(found.Id, cancellationToken) is null
        )
        {
            return SharedSubscriptionRejection.NotShared;
        }

        var members = await context
            .Set<SharedSubscriptionMember>()
            .Where(member => member.SharedSubscriptionId == found.Id)
            .Select(member => new
            {
                member.Id,
                member.AccountId,
                IsInScope = context
                    .Set<SyncMemberEntry>()
                    .Any(entry => entry.ScopeId == scopeId && entry.AccountId == member.AccountId && entry.State == SyncMemberState.Active),
            })
            .ToListAsync(cancellationToken);
        // Left or removed since the lookup without a lock
        if (members.SingleOrDefault(member => member.AccountId == accountId) is not { } sender)
        {
            return SharedSubscriptionRejection.NotShared;
        }

        await context.Set<ScopeOffer>().Where(offer => offer.ScopeId == scopeId).ExecuteDeleteAsync(cancellationToken);
        context.AddRange(
            members
                .Where(member => !member.IsInScope)
                .Select(recipient => new ScopeOffer
                {
                    ScopeId = scopeId,
                    SenderMemberId = sender.Id,
                    RecipientMemberId = recipient.Id,
                    ExpiresAt = expiresAt,
                })
        );
        return null;
    }

    private async Task<bool> TryAnswerAsync(Guid accountId, Guid scopeId, ScopeOfferAnswer answer, CancellationToken cancellationToken) =>
        await OpenOffersOf(accountId, scopeId)
            .ExecuteUpdateAsync(setters => setters.SetProperty(offer => offer.Answer, answer), cancellationToken) > 0;

    // A repetition must not name the persons of another shared subscription, to which a later owner has offered the list
    private IQueryable<SharedSubscriptionMember> RecipientsInSharedSubscriptionOf(Guid payerAccountId, Guid scopeId) =>
        context
            .Set<SharedSubscriptionMember>()
            .Where(member =>
                context.Set<ScopeOffer>().Any(offer => offer.ScopeId == scopeId && offer.RecipientMemberId == member.Id)
                && context
                    .Set<SharedSubscription>()
                    .Any(shared => shared.Id == member.SharedSubscriptionId && shared.PayerAccountId == payerAccountId)
            );

    private IQueryable<ScopeOffer> OpenOffersOf(Guid accountId, Guid scopeId)
    {
        var now = timeProvider.GetUtcNow();
        return context
            .Set<ScopeOffer>()
            .Where(offer =>
                offer.ScopeId == scopeId
                && offer.Answer == null
                && offer.ExpiresAt > now
                && context
                    .Set<SharedSubscriptionMember>()
                    .Any(recipient => recipient.Id == offer.RecipientMemberId && recipient.AccountId == accountId)
            );
    }
}
