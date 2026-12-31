using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Extensions;
using Murmli.Backend.Api.Sharing;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Membership;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed class SharedSubscriptionReader(
    MurmliDbContext context,
    AccountAccessReader accessReader,
    CreditLedger creditLedger,
    BillingSettingsReader settingsReader,
    SyncMembership syncMembership,
    TimeProvider timeProvider
)
{
    public Task<SharedSubscription?> FindOfAccountAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        context
            .Set<SharedSubscriptionMember>()
            .Where(member => member.AccountId == accountId)
            .Join(context.Set<SharedSubscription>(), member => member.SharedSubscriptionId, shared => shared.Id, (_, shared) => shared)
            .AsNoTracking()
            .SingleOrDefaultAsync(cancellationToken);

    // Also true before the first invitation, which opens the shared subscription
    public async Task<bool> IsPayerAsync(Guid accountId, CancellationToken cancellationToken = default) =>
        await IsPayerAsync(accountId, (await FindOfAccountAsync(accountId, cancellationToken))?.PayerAccountId, cancellationToken);

    public async Task<string?> ReadJoinRejectionAsync(Guid accountId, Guid sharedSubscriptionId, CancellationToken cancellationToken = default)
    {
        var maximumPersons = await settingsReader.GetAsync(BillingSettings.SharedSubscriptionMaximumPersons, cancellationToken);
        var account = await context
            .Users.Where(user => user.Id == accountId)
            .Select(user => new
            {
                user.IsLocked,
                IsPayer = context.Set<SharedSubscription>().Any(shared => shared.PayerAccountId == accountId),
                IsMember = context.Set<SharedSubscriptionMember>().Any(member => member.AccountId == accountId),
                IsRefundLocked = context.Set<CreditBalance>().Any(balance => balance.AccountId == accountId && balance.IsRefundLocked),
                PersonCount = context.Set<SharedSubscriptionMember>().Count(member => member.SharedSubscriptionId == sharedSubscriptionId),
            })
            .SingleOrDefaultAsync(cancellationToken);
        return account switch
        {
            null => SyncMembershipRejection.AccountGone,
            { IsLocked: true } => SyncMembershipRejection.AccountLocked,
            { IsPayer: true } => SharedSubscriptionRejection.PayerCannotJoin,
            { IsRefundLocked: true } => SharedSubscriptionRejection.RefundLocked,
            { IsMember: true } => SharedSubscriptionRejection.AlreadyShared,
            _ when account.PersonCount >= maximumPersons => SharedSubscriptionRejection.Full,
            _ => null,
        };
    }

    public async Task<SharedSubscriptionStateResponse> ReadStateAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var now = timeProvider.GetUtcNow();
        // Read before the role: an approval in between would otherwise show neither the join nor the membership
        var joins = await context
            .Set<SharedSubscriptionJoin>()
            .Where(join => join.AccountId == accountId)
            .OrderByDescending(join => join.EndsAt)
            .ThenBy(join => join.Id)
            .Select(join => new
            {
                join.Id,
                join.SharedSubscriptionId,
                // Past the converter, which fails on a state a newer version has stored
                State = (string)(object)join.State,
                IsOver = join.EndsAt <= now || join.SharedSubscriptionId == null,
                PayerName = context
                    .Set<SharedSubscription>()
                    .Where(joined => joined.Id == join.SharedSubscriptionId)
                    .Join(context.Users, joined => joined.PayerAccountId, user => user.Id, (_, user) => user.DisplayName ?? "")
                    .SingleOrDefault(),
            })
            .ToListAsync(cancellationToken);
        var shared = await context
            .Set<SharedSubscriptionMember>()
            .Where(member => member.AccountId == accountId)
            .Join(context.Set<SharedSubscription>(), member => member.SharedSubscriptionId, joined => joined.Id, (_, joined) => joined)
            .Join(
                context.Users,
                joined => joined.PayerAccountId,
                user => user.Id,
                (joined, user) =>
                    new
                    {
                        joined.Id,
                        joined.PayerAccountId,
                        PayerName = user.DisplayName ?? "",
                    }
            )
            .SingleOrDefaultAsync(cancellationToken);
        return new SharedSubscriptionStateResponse(
            shared is null ? SharedSubscriptionStanding.None
                : shared.PayerAccountId == accountId ? SharedSubscriptionStanding.Payer
                : SharedSubscriptionStanding.Member,
            shared?.PayerName,
            await IsPayerAsync(accountId, shared?.PayerAccountId, cancellationToken)
                && !await accessReader.IsLockedAsync(accountId, cancellationToken),
            [
                .. joins
                    // An approved join says something only while its membership lasts
                    .Where(join =>
                        join.State != SharedSubscriptionJoinState.Approved.Key
                        || (shared is not null && join.SharedSubscriptionId == shared.Id)
                    )
                    .Select(join => new SharedSubscriptionOwnJoinResponse(
                        join.Id,
                        join.PayerName,
                        join.IsOver && join.State == SharedSubscriptionJoinState.Waiting.Key ? SharedSubscriptionJoinState.Expired.Key : join.State
                    )),
            ],
            // Read after the role and only for its shared subscription, so no offer appears next to another one or none
            shared is null ? [] : await ReadOffersAsync(accountId, shared.Id, now, cancellationToken),
            now.ToUnixTimeMilliseconds()
        );
    }

    // Null for an account that is not the payer
    public async Task<SharedSubscriptionOverviewResponse?> ReadOverviewAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var shared = await FindOfAccountAsync(accountId, cancellationToken);
        if (!await IsPayerAsync(accountId, shared?.PayerAccountId, cancellationToken))
        {
            return null;
        }

        var now = timeProvider.GetUtcNow();
        var sharedSubscriptionId = shared?.Id;
        var invitations = await context
            .Set<SharedSubscriptionInvitation>()
            .Where(invitation => invitation.SharedSubscriptionId == sharedSubscriptionId && !invitation.IsRevoked && invitation.ExpiresAt > now)
            .OrderBy(invitation => invitation.ExpiresAt)
            .ThenBy(invitation => invitation.Id)
            .Select(invitation => new { invitation.Id, invitation.ExpiresAt })
            .ToListAsync(cancellationToken);
        var joins = await context
            .Set<SharedSubscriptionJoin>()
            .Where(join => join.SharedSubscriptionId == sharedSubscriptionId)
            .WhereOpen(now)
            .Join(context.Users, join => join.AccountId, user => user.Id, (join, user) => new { join.Id, join.EndsAt, user.DisplayName })
            .OrderBy(join => join.EndsAt)
            .ThenBy(join => join.Id)
            .Select(join => new SharedSubscriptionWaitingJoinResponse(join.Id, join.DisplayName ?? ""))
            .ToListAsync(cancellationToken);
        var members = await ReadPersonsAsync(
            context
                .Set<SharedSubscriptionMember>()
                .Where(member => member.SharedSubscriptionId == sharedSubscriptionId && member.AccountId != accountId),
            cancellationToken
        );
        var usages = await creditLedger.GetUsageOfRunningPeriodAsync(accountId, cancellationToken);
        return new SharedSubscriptionOverviewResponse(
            [.. invitations.Select(invitation => new InvitationResponse(invitation.Id, invitation.ExpiresAt.ToUnixTimeMilliseconds()))],
            joins,
            [
                .. members.Select(member => new SharedSubscriptionMemberUsageResponse(
                    member.MemberId,
                    member.Name,
                    GetPercent(usages, usage => usage.OrderingAccountId == member.AccountId)
                )),
            ],
            GetPercent(usages, usage => usage.OrderingAccountId == accountId),
            GetPercent(
                usages,
                usage => usage.OrderingAccountId != accountId && members.All(member => member.AccountId != usage.OrderingAccountId)
            ),
            now.ToUnixTimeMilliseconds()
        );
    }

    public Task<List<SharedSubscriptionPerson>> ReadPersonsAsync(
        IQueryable<SharedSubscriptionMember> members,
        CancellationToken cancellationToken = default
    ) =>
        members
            .Join(context.Users, member => member.AccountId, user => user.Id, (member, user) => new { member.Id, member.AccountId, Name = user.DisplayName ?? "" })
            .OrderBy(member => member.Name)
            .ThenBy(member => member.Id)
            .Select(member => new SharedSubscriptionPerson(member.Id, member.AccountId, member.Name))
            .ToListAsync(cancellationToken);

    private static int GetPercent(List<CreditUsage> usages, Func<CreditUsage, bool> isCounted)
    {
        var total = usages.Sum(usage => usage.Amount);
        return total == 0
            ? 0
            : (int)Math.Round(100m * usages.Where(isCounted).Sum(usage => usage.Amount) / total, MidpointRounding.AwayFromZero);
    }

    private async Task<bool> IsPayerAsync(Guid accountId, Guid? payerAccountId, CancellationToken cancellationToken) =>
        (payerAccountId is null || payerAccountId == accountId) && await accessReader.HasShareableSubscriptionAsync(accountId, cancellationToken);

    private async Task<IReadOnlyList<ScopeOfferResponse>> ReadOffersAsync(
        Guid accountId,
        Guid sharedSubscriptionId,
        DateTimeOffset now,
        CancellationToken cancellationToken
    )
    {
        var members = context.Set<SharedSubscriptionMember>();
        var offers = await context
            .Set<ScopeOffer>()
            .Where(offer =>
                members.Any(recipient =>
                    recipient.Id == offer.RecipientMemberId
                    && recipient.AccountId == accountId
                    && recipient.SharedSubscriptionId == sharedSubscriptionId
                )
                && offer.ExpiresAt > now
                && (offer.Answer == null || offer.Answer == ScopeOfferAnswer.Declined)
                // Joined by another way in the meantime
                && !context
                    .Set<SyncMemberEntry>()
                    .Any(entry => entry.ScopeId == offer.ScopeId && entry.AccountId == accountId && entry.State == SyncMemberState.Active)
            )
            .OrderBy(offer => offer.ExpiresAt)
            .ThenBy(offer => offer.ScopeId)
            .Select(offer => new
            {
                offer.ScopeId,
                offer.ExpiresAt,
                IsDeclined = offer.Answer != null,
                SenderName = members
                    .Where(sender => sender.Id == offer.SenderMemberId)
                    .Join(context.Users, sender => sender.AccountId, user => user.Id, (_, user) => user.DisplayName)
                    .SingleOrDefault(),
            })
            .ToListAsync(cancellationToken);
        var responses = new List<ScopeOfferResponse>();
        foreach (var offer in offers)
        {
            // Null when the list has gone since the query
            if (await syncMembership.ReadScopeLabelAsync(offer.ScopeId, cancellationToken) is { } scope)
            {
                responses.Add(
                    new ScopeOfferResponse(
                        offer.ScopeId,
                        scope.Kind,
                        scope.Label,
                        offer.SenderName ?? "",
                        offer.IsDeclined,
                        offer.ExpiresAt.ToUnixTimeMilliseconds()
                    )
                );
            }
        }

        return responses;
    }
}
