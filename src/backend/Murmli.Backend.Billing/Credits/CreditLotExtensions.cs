using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Credits;

internal static class CreditLotExtensions
{
    public static bool IsDue(this CreditLot lot, DateTimeOffset now) => lot.ExpiresAt <= now;

    public static long GetTotal(this IEnumerable<CreditLot> lots) => lots.Sum(lot => (long)lot.Remaining);

    // The last due expiry that took the balance below the threshold of the reason credits, whether it is booked yet or not
    public static DateTimeOffset? FindDepletion(this IReadOnlyCollection<CreditLot> openLots, DateTimeOffset now)
    {
        DateTimeOffset? depletedAt = null;
        var total = openLots.GetTotal();
        foreach (var lot in openLots.Where(lot => lot.IsDue(now)).OrderBy(lot => lot.ExpiresAt))
        {
            var remainingTotal = total - lot.Remaining;
            if (total > 0 && remainingTotal <= 0)
            {
                depletedAt = lot.ExpiresAt;
            }

            total = remainingTotal;
        }

        return depletedAt;
    }
}
