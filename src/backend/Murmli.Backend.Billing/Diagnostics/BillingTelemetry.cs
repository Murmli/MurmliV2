using System.Diagnostics.Metrics;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Diagnostics;

internal sealed class BillingTelemetry
{
    private readonly Counter<long> bookings;

    private readonly Counter<long> revenueCatFailures;

    public BillingTelemetry(IMeterFactory meterFactory)
    {
        var meter = meterFactory.Create("Murmli.Backend.Billing");
        bookings = meter.CreateCounter<long>("murmli.billing.bookings", "{booking}");
        revenueCatFailures = meter.CreateCounter<long>("murmli.billing.revenuecat.failures", "{failure}");
    }

    public void RecordBooking(CreditBookingKind kind) =>
        bookings.Add(1, new KeyValuePair<string, object?>("murmli.billing.booking.kind", kind.Key));

    public void RecordRevenueCatFailure(RevenueCatFailure failure) =>
        revenueCatFailures.Add(1, new KeyValuePair<string, object?>("murmli.billing.revenuecat.failure.reason", failure.Key));
}
