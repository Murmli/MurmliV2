using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccountAiUsageReport(MurmliDbContext context)
{
    public async Task<AdminAccountAiUsageResponse> CreateAsync(Guid accountId, AiUsagePeriod period, CancellationToken cancellationToken = default)
    {
        var ordersByDay = await context
            .Set<CreditBooking>()
            // Only debits and reversals name who ordered, and an order has exactly one debit, the one below 0
            .Where(booking =>
                booking.OrderingAccountId == accountId && booking.Amount < 0 && booking.BookedAt >= period.Start && booking.BookedAt < period.End
            )
            .GroupBy(booking =>
                DateOnly.FromDateTime(TimeZoneInfo.ConvertTimeBySystemTimeZoneId(booking.BookedAt.UtcDateTime, GermanCalendar.TimeZoneId))
            )
            .Select(group => new { Day = group.Key, Orders = group.LongCount() })
            .ToDictionaryAsync(group => group.Day, group => group.Orders, cancellationToken);
        return new AdminAccountAiUsageResponse(
            period.From,
            period.To,
            ordersByDay.Values.Sum(),
            [.. period.Days.Select(day => new AdminAccountAiUsageDayResponse(day, ordersByDay.GetValueOrDefault(day)))]
        );
    }
}
