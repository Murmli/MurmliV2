namespace Murmli.Backend.Api.Admin;

internal static class AiUsagePeriod
{
    private const int DefaultDayCount = 30;

    private const int MaximumDayCount = 366;

    public static (DateOnly From, DateOnly To)? Find(DateOnly? from, DateOnly? to, TimeProvider timeProvider)
    {
        if (from is null && to is null)
        {
            var today = GermanCalendar.GetToday(timeProvider);
            return (today.AddDays(1 - DefaultDayCount), today);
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
            return null;
        }

        return (firstDay, lastDay);
    }
}
