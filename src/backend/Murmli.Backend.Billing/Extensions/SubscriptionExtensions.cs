using Murmli.Backend.Billing.RevenueCat;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Extensions;

internal static class SubscriptionExtensions
{
    private const string ExpiredStatus = "expired";

    private const string ActiveStatus = "active";

    private const string GracePeriodStatus = "in_grace_period";

    // An end reported this shortly before the stored one is the regular end seen by a slow clock
    private static readonly TimeSpan ClockTolerance = TimeSpan.FromMinutes(1);

    // Without a report RevenueCat no longer lists the subscription for the account. Returns whether a refund of the paid period came to light
    public static bool Apply(this Subscription subscription, RevenueCatSubscription? reported, DateTimeOffset now, TimeSpan renewalTolerance)
    {
        subscription.Status = reported?.Status;
        subscription.GivesAccess = reported?.GivesAccess ?? false;
        if (reported is not null)
        {
            subscription.ProductId = reported.ProductId;
            subscription.Environment = reported.Environment;
            subscription.AutoRenewalStatus = reported.AutoRenewalStatus;
            subscription.ManagementUrl = reported.ManagementUrl;
            subscription.PeriodStartsAt = DateTimeOffset.FromUnixTimeMilliseconds(reported.CurrentPeriodStartsAt);
            subscription.PeriodEndsAt = reported.CurrentPeriodEndsAt is { } end ? DateTimeOffset.FromUnixTimeMilliseconds(end) : null;
            if (subscription.IsPaymentProven(reported.PendingPayment, now))
            {
                subscription.PaidPeriodStartsAt = subscription.PeriodStartsAt;
                subscription.PaidPeriodEndsAt = subscription.PeriodEndsAt;
            }
        }

        var isRefunded =
            subscription is { GivesAccess: false, Status: ExpiredStatus }
            && subscription.PaidPeriodStartsAt != subscription.RefundedPeriodStartsAt
            && subscription.PaidPeriodEndsAt > now + ClockTolerance;
        if (isRefunded)
        {
            subscription.RefundedPeriodStartsAt = subscription.PaidPeriodStartsAt;
        }

        subscription.ActiveUntil = subscription.GetActiveUntil(now, renewalTolerance);
        return isRefunded;
    }

    public static bool HasRunningPaidPeriod(this Subscription subscription, DateTimeOffset now) =>
        subscription.GivesAccess && subscription.PaidPeriodEndsAt > now && subscription.PaidPeriodStartsAt != subscription.RefundedPeriodStartsAt;

    // Google Play keeps the status beyond the end of an unpaid period, and a store grace period can already show the next one
    private static bool IsPaymentProven(this Subscription subscription, bool isPaymentPending, DateTimeOffset now) =>
        subscription is { GivesAccess: true, Status: ActiveStatus }
        && !isPaymentPending
        && subscription.PeriodEndsAt > now
        && (subscription.PaidPeriodStartsAt is null || subscription.PeriodStartsAt >= subscription.PaidPeriodStartsAt);

    private static DateTimeOffset? GetActiveUntil(this Subscription subscription, DateTimeOffset now, TimeSpan renewalTolerance)
    {
        if (subscription.RefundedPeriodStartsAt is not null && subscription.PaidPeriodStartsAt == subscription.RefundedPeriodStartsAt)
        {
            return null;
        }

        if (subscription.GivesAccess)
        {
            // RevenueCat may keep the end of the unpaid period while the grace period of the store runs
            return subscription.Status == GracePeriodStatus && subscription.PeriodEndsAt <= now
                ? DateTimeOffset.MaxValue
                : subscription.PeriodEndsAt ?? DateTimeOffset.MaxValue;
        }

        // Around a renewal a store can show no access for a while without reporting an end
        return
            subscription.Status != ExpiredStatus
            && subscription.ActiveUntil <= now + ClockTolerance
            && now < subscription.ActiveUntil + renewalTolerance
            ? subscription.ActiveUntil
            : null;
    }
}
