using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Problems;

namespace Murmli.Backend.Api.Admin;

internal static class AiUsageEndpoints
{
    private const int DefaultDayCount = 30;

    private const int MaximumDayCount = 366;

    public static async Task<IResult> GetUsageAsync(
        DateOnly? from,
        DateOnly? to,
        [FromServices] AiUsageReport report,
        [FromServices] TimeProvider timeProvider,
        CancellationToken cancellationToken
    )
    {
        if (from is null && to is null)
        {
            var today = GermanCalendar.GetToday(timeProvider);
            return TypedResults.Ok(await report.CreateAsync(today.AddDays(1 - DefaultDayCount), today, cancellationToken));
        }

        if (
            from is not { } firstDay
            || to is not { } lastDay
            || lastDay < firstDay
            || lastDay.DayNumber - firstDay.DayNumber >= MaximumDayCount
            // A period ends at the start of the next day, and this one has none
            || lastDay == DateOnly.MaxValue
        )
        {
            return CommonProblems.InvalidRequest();
        }

        return TypedResults.Ok(await report.CreateAsync(firstDay, lastDay, cancellationToken));
    }
}
