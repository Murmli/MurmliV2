using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Diagnostics;
using Murmli.Backend.Billing.Extensions;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Billing.Subscriptions;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;
using Npgsql;
using OpenTelemetry;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed partial class RevenueCatRunner
{
    private const int MaximumReconciliationsPerTurn = 100;

    // Longer than the slowest answer, so only a stopped instance loses its claim or its turn
    private static readonly TimeSpan ClaimDuration = TimeSpan.FromMinutes(2);

    private static readonly TimeSpan TurnInterval = TimeSpan.FromMinutes(1);

    private static readonly TimeSpan MinimumRetryDelay = TimeSpan.FromSeconds(30);

    private static readonly TimeSpan MaximumRetryDelay = TimeSpan.FromHours(1);

    // RevenueCat shows a renewed period of the App Store only once it has started, and reports nothing then
    private static readonly TimeSpan RenewalCheckDelay = TimeSpan.FromMinutes(1);

    // An expired subscription can still renew, for example after a refund, and its event can be lost or come before RevenueCat shows the new period
    private static readonly TimeSpan LateRenewalWindow = TimeSpan.FromDays(1);

    private readonly IServiceScopeFactory scopeFactory;

    private readonly BillingTelemetry telemetry;

    private readonly TimeProvider timeProvider;

    private readonly RevenueCatOptions options;

    private readonly ILogger<RevenueCatRunner> logger;

    internal RevenueCatRunner(
        IServiceScopeFactory scopeFactory,
        BillingTelemetry telemetry,
        TimeProvider timeProvider,
        IOptions<RevenueCatOptions> options,
        ILogger<RevenueCatRunner> logger
    )
    {
        this.scopeFactory = scopeFactory;
        this.telemetry = telemetry;
        this.timeProvider = timeProvider;
        this.options = options.Value;
        this.logger = logger;
    }

    public async Task RunAsync(CancellationToken cancellationToken = default)
    {
        if (!await TryProcessEventsAsync(cancellationToken) || await TryTakeTurnAsync(heldUntil: null, cancellationToken) is not { } turnEndsAt)
        {
            return;
        }

        await RemoveExpiredAsync(cancellationToken);
        foreach (var accountId in await FindAccountsToReconcileAsync(cancellationToken))
        {
            // Somebody waits for the events, nobody for the reconciliation
            if (!await TryProcessEventsAsync(cancellationToken) || await TryTakeTurnAsync(turnEndsAt, cancellationToken) is not { } renewedTurnEndsAt)
            {
                return;
            }

            turnEndsAt = renewedTurnEndsAt;
            if (!await TryReconcileAsync(accountId, cancellationToken))
            {
                return;
            }
        }
    }

    // False once the rate limit of the project is reached
    private async Task<bool> TryProcessEventsAsync(CancellationToken cancellationToken)
    {
        while (await ClaimDueEventAsync(cancellationToken) is { } claimedEvent)
        {
            if (!await TryProcessEventAsync(claimedEvent, cancellationToken))
            {
                return false;
            }
        }

        return true;
    }

    private async Task<RevenueCatEvent?> ClaimDueEventAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        // An idle instance polls every few seconds, without this every poll would leave traces and command logs
        using var suppression = SuppressInstrumentationScope.Begin();
        var now = timeProvider.GetUtcNow();
        return (
            await scope
                .ServiceProvider.GetRequiredService<MurmliDbContext>()
                .Set<RevenueCatEvent>()
                .FromSql(
                    $"""
                    UPDATE billing.revenuecat_events SET next_attempt_at = {now + ClaimDuration}
                    WHERE id = (
                        SELECT id FROM billing.revenuecat_events
                        WHERE next_attempt_at <= {now}
                        ORDER BY next_attempt_at
                        LIMIT 1
                        FOR UPDATE SKIP LOCKED
                    )
                    RETURNING *
                    """
                )
                .AsNoTracking()
                .ToListAsync(cancellationToken)
        ).SingleOrDefault();
    }

    private async Task<bool> TryProcessEventAsync(RevenueCatEvent claimedEvent, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        // The end of the claim identifies it: an instance that lost its claim changes nothing
        var ownedEvent = context
            .Set<RevenueCatEvent>()
            .Where(storedEvent => storedEvent.Id == claimedEvent.Id && storedEvent.NextAttemptAt == claimedEvent.NextAttemptAt);
        var content = RevenueCatEventContent.Read(claimedEvent.Body!);
        if (content is null)
        {
            LogEventUnreadable(claimedEvent.Id);
            await ownedEvent.ExecuteUpdateAsync(
                setters => setters.SetProperty(storedEvent => storedEvent.NextAttemptAt, (DateTimeOffset?)null),
                cancellationToken
            );
            Record(RevenueCatEventOutcome.Unreadable);
            return true;
        }

        if (!await TryKeepEventIdAsync(context, claimedEvent.Id, content.EventId, cancellationToken))
        {
            await ownedEvent.ExecuteDeleteAsync(cancellationToken);
            Record(RevenueCatEventOutcome.Duplicate);
            return true;
        }

        var hasFailed = false;
        TimeSpan? retryAfter = null;
        foreach (var accountId in content.AccountIds)
        {
            try
            {
                if (
                    await scope.ServiceProvider.GetRequiredService<SubscriptionRefresher>().RefreshAsync(accountId, cancellationToken)
                    == SubscriptionRefreshResult.AccountGone
                )
                {
                    await scope.ServiceProvider.GetRequiredService<RevenueCatCustomerRemover>().RemoveAgainAsync(accountId, cancellationToken);
                }
            }
            // After a transfer the other account must not wait for the one that fails
            catch (RevenueCatUnavailableException exception)
            {
                hasFailed = true;
                if (retryAfter is null || exception.RetryAfter > retryAfter)
                {
                    retryAfter = exception.RetryAfter;
                }
            }
            catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
            {
                hasFailed = true;
                LogProcessingInterrupted(exception);
            }
        }

        if (hasFailed)
        {
            // Waiting as long as the event is old doubles the distance with every attempt
            var age = timeProvider.GetUtcNow() - claimedEvent.ReceivedAt;
            var delay = TimeSpan.FromTicks(Math.Clamp(age.Ticks, MinimumRetryDelay.Ticks, MaximumRetryDelay.Ticks));
            DateTimeOffset? nextAttemptAt = timeProvider.GetUtcNow() + (retryAfter > delay ? retryAfter.Value : delay);
            await ownedEvent.ExecuteUpdateAsync(
                setters => setters.SetProperty(storedEvent => storedEvent.NextAttemptAt, nextAttemptAt),
                cancellationToken
            );
            Record(RevenueCatEventOutcome.Deferred);
            return retryAfter is null;
        }

        await ownedEvent.ExecuteUpdateAsync(
            setters =>
                setters
                    .SetProperty(storedEvent => storedEvent.Body, (byte[]?)null)
                    .SetProperty(storedEvent => storedEvent.NextAttemptAt, (DateTimeOffset?)null),
            cancellationToken
        );
        Record(RevenueCatEventOutcome.Processed);
        return true;

        void Record(RevenueCatEventOutcome outcome) =>
            telemetry.RecordEvent(content?.EventType ?? "", outcome, timeProvider.GetUtcNow() - claimedEvent.ReceivedAt);
    }

    // False for a second delivery of the same event
    private static async Task<bool> TryKeepEventIdAsync(MurmliDbContext context, Guid id, string eventId, CancellationToken cancellationToken)
    {
        try
        {
            return await context
                    .Set<RevenueCatEvent>()
                    .Where(storedEvent =>
                        storedEvent.Id == id && !context.Set<RevenueCatEvent>().Any(other => other.EventId == eventId && other.Id != id)
                    )
                    .ExecuteUpdateAsync(setters => setters.SetProperty(storedEvent => storedEvent.EventId, eventId), cancellationToken) == 1;
        }
        catch (PostgresException exception) when (exception.SqlState == PostgresErrorCodes.UniqueViolation)
        {
            return false;
        }
    }

    // One instance at a time: the due time is the claim, and every renewal moves it
    private async Task<DateTimeOffset?> TryTakeTurnAsync(DateTimeOffset? heldUntil, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var now = timeProvider.GetUtcNow();
        var turnEndsAt = now + TurnInterval;
        using (SuppressInstrumentationScope.Begin())
        {
            return
                await scope
                    .ServiceProvider.GetRequiredService<MurmliDbContext>()
                    .Set<RevenueCatReconciliation>()
                    .Where(reconciliation => heldUntil == null ? reconciliation.NextRunAt <= now : reconciliation.NextRunAt == heldUntil)
                    .ExecuteUpdateAsync(setters => setters.SetProperty(reconciliation => reconciliation.NextRunAt, turnEndsAt), cancellationToken)
                == 1
                ? turnEndsAt
                : null;
        }
    }

    private async Task RemoveExpiredAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        var settingsReader = scope.ServiceProvider.GetRequiredService<BillingSettingsReader>();
        var now = timeProvider.GetUtcNow();
        var eventsKeptSince = now - await settingsReader.GetAsync(BillingSettings.RevenueCatEventRetention, cancellationToken);
        await context.Set<RevenueCatEvent>().Where(storedEvent => storedEvent.ReceivedAt < eventsKeptSince).ExecuteDeleteAsync(cancellationToken);
        var deletionsKeptSince = now - await settingsReader.GetAsync(BillingSettings.RevenueCatDeletionRetention, cancellationToken);
        await context.Set<RevenueCatDeletion>().Where(deletion => deletion.DeletedAt < deletionsKeptSince).ExecuteDeleteAsync(cancellationToken);
    }

    private async Task<List<Guid>> FindAccountsToReconcileAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        var now = timeProvider.GetUtcNow();
        var staleSince = now - options.ReconciliationInterval;
        var endedBefore = now - RenewalCheckDelay;
        return await context
            .Set<Subscription>()
            // One that is no longer listed may come back as long as its period runs
            .Where(subscription =>
                subscription.Status == null
                    ? subscription.ActiveUntil != null || subscription.PeriodEndsAt > now
                    : subscription.Status != SubscriptionExtensions.ExpiredStatus
                        || subscription.FetchedAt < subscription.PaidPeriodEndsAt + LateRenewalWindow
            )
            .Where(subscription =>
                subscription.FetchedAt <= staleSince
                // Asking again after as long as the end was over at the last query doubles the distance with every query
                || (subscription.PeriodEndsAt <= endedBefore && now - subscription.FetchedAt >= subscription.FetchedAt - subscription.PeriodEndsAt)
            )
            .Where(subscription => context.Users.Any(user => user.Id == subscription.AccountId && user.DeletionStartedAt == null))
            .GroupBy(subscription => subscription.AccountId)
            .OrderBy(subscriptions => subscriptions.Min(subscription => subscription.FetchedAt))
            .Select(subscriptions => subscriptions.Key)
            .Take(MaximumReconciliationsPerTurn)
            .ToListAsync(cancellationToken);
    }

    // False once the rate limit of the project is reached, any other failure may concern this account only
    private async Task<bool> TryReconcileAsync(Guid accountId, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        try
        {
            if (
                await scope.ServiceProvider.GetRequiredService<SubscriptionRefresher>().RefreshAsync(accountId, cancellationToken)
                == SubscriptionRefreshResult.Changed
            )
            {
                telemetry.RecordDeviation();
            }

            return true;
        }
        catch (RevenueCatUnavailableException exception)
        {
            return exception.RetryAfter is null;
        }
        catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
        {
            LogProcessingInterrupted(exception);
            return true;
        }
    }
}
