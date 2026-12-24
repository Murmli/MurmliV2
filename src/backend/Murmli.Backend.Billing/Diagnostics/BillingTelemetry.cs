using System.Diagnostics.Metrics;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Diagnostics;

internal sealed class BillingTelemetry(IMeterFactory meterFactory)
{
    private readonly Counter<long> bookings = meterFactory
        .Create("Murmli.Backend.Billing")
        .CreateCounter<long>("murmli.billing.bookings", "{booking}");

    public void RecordBooking(CreditBookingKind kind) =>
        bookings.Add(1, new KeyValuePair<string, object?>("murmli.billing.booking.kind", kind.Key));
}
