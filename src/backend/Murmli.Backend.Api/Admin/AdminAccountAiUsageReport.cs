using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Admin;

internal sealed class AdminAccountAiUsageReport(MurmliDbContext context)
{
    public async Task<AdminAccountAiUsageResponse> CreateAsync(
        Guid accountId,
        DateOnly from,
        DateOnly to,
        CancellationToken cancellationToken = default
    )
    {
        var start = GermanCalendar.GetStart(from);
        var end = GermanCalendar.GetStart(to.AddDays(1));
        var ordersByDay = await context
            .Set<CreditBooking>()
            // Only debits and reversals name who ordered, and an order has exactly one debit, the one below 0
            .Where(booking =>
                booking.OrderingAccountId == accountId && booking.Amount < 0 && booking.BookedAt >= start && booking.BookedAt < end
            )
            .GroupBy(booking =>
                DateOnly.FromDateTime(TimeZoneInfo.ConvertTimeBySystemTimeZoneId(booking.BookedAt.UtcDateTime, GermanCalendar.TimeZoneId))
            )
            .Select(group => new { Day = group.Key, Orders = group.LongCount() })
            .ToDictionaryAsync(group => group.Day, group => group.Orders, cancellationToken);
        return new AdminAccountAiUsageResponse(
            from,
            to,
            ordersByDay.Values.Sum(),
            [
                .. Enumerable
                    .Range(from.DayNumber, to.DayNumber - from.DayNumber + 1)
                    .Select(DateOnly.FromDayNumber)
                    .Select(day => new AdminAccountAiUsageDayResponse(day, ordersByDay.GetValueOrDefault(day))),
            ]
        );
    }
}
