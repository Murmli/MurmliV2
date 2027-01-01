namespace Murmli.Backend.Api.Admin;

internal sealed record AiUsagePeriod(DateOnly From, DateOnly To)
{
    private const int DefaultDayCount = 30;

    private const int MaximumDayCount = 366;

    public DateTimeOffset Start => GermanCalendar.GetStart(From);

    public DateTimeOffset End => GermanCalendar.GetStart(To.AddDays(1));

    public IEnumerable<DateOnly> Days => Enumerable.Range(From.DayNumber, To.DayNumber - From.DayNumber + 1).Select(DateOnly.FromDayNumber);

    public static AiUsagePeriod? Find(DateOnly? from, DateOnly? to, TimeProvider timeProvider)
    {
        if (from is null && to is null)
        {
            var today = GermanCalendar.GetToday(timeProvider);
            return new AiUsagePeriod(today.AddDays(1 - DefaultDayCount), today);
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

        return new AiUsagePeriod(firstDay, lastDay);
    }
}
