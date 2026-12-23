using System.Collections.Frozen;
using System.Diagnostics.Metrics;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Diagnostics;

internal sealed class BillingTelemetry
{
    private static readonly FrozenSet<string> KnownEventTypes = FrozenSet.ToFrozenSet([
        "BILLING_ISSUE",
        "CANCELLATION",
        "EXPIRATION",
        "INITIAL_PURCHASE",
        "PRODUCT_CHANGE",
        "REFUND_REVERSED",
        "RENEWAL",
        "SUBSCRIPTION_EXTENDED",
        "SUBSCRIPTION_PAUSED",
        "TEST",
        "TRANSFER",
        "UNCANCELLATION",
    ]);

    private readonly Counter<long> bookings;

    private readonly Counter<long> receivedEvents;

    private readonly Counter<long> processedEvents;

    private readonly Histogram<double> eventDelay;

    private readonly Counter<long> revenueCatFailures;

    private readonly Counter<long> deviations;

    public BillingTelemetry(IMeterFactory meterFactory)
    {
        var meter = meterFactory.Create("Murmli.Backend.Billing");
        bookings = meter.CreateCounter<long>("murmli.billing.bookings", "{booking}");
        receivedEvents = meter.CreateCounter<long>("murmli.billing.revenuecat.events.received", "{event}");
        processedEvents = meter.CreateCounter<long>("murmli.billing.revenuecat.events.processed", "{event}");
        eventDelay = meter.CreateHistogram<double>("murmli.billing.revenuecat.event.delay", "s");
        revenueCatFailures = meter.CreateCounter<long>("murmli.billing.revenuecat.failures", "{failure}");
        deviations = meter.CreateCounter<long>("murmli.billing.revenuecat.deviations", "{deviation}");
    }

    public void RecordBooking(CreditBooking booking)
    {
        var origin = booking.ActionKind is null || booking.OrderingAccountId == booking.AccountId ? CreditOrigin.Own : CreditOrigin.Payer;
        bookings.Add(
            1,
            new KeyValuePair<string, object?>("murmli.billing.booking.kind", booking.Kind.Key),
            new KeyValuePair<string, object?>("murmli.billing.booking.origin", origin.Key)
        );
    }

    public void RecordEventReceived() => receivedEvents.Add(1);

    public void RecordEvent(string eventType, RevenueCatEventOutcome outcome, TimeSpan delay)
    {
        processedEvents.Add(
            1,
            new KeyValuePair<string, object?>("murmli.billing.revenuecat.event.type", KnownEventTypes.Contains(eventType) ? eventType : "unknown"),
            new KeyValuePair<string, object?>("murmli.billing.revenuecat.event.outcome", outcome.Key)
        );
        if (outcome == RevenueCatEventOutcome.Processed)
        {
            eventDelay.Record(delay.TotalSeconds);
        }
    }

    public void RecordRevenueCatFailure(RevenueCatFailure failure) =>
        revenueCatFailures.Add(1, new KeyValuePair<string, object?>("murmli.billing.revenuecat.failure.reason", failure.Key));

    public void RecordDeviation() => deviations.Add(1);
}
