namespace Murmli.Backend.Api.Admin;

internal static class GermanCalendar
{
    public const string TimeZoneId = "Europe/Berlin";

    private static readonly TimeZoneInfo TimeZone = TimeZoneInfo.FindSystemTimeZoneById(TimeZoneId);

    public static DateOnly GetToday(TimeProvider timeProvider) =>
        DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(timeProvider.GetUtcNow(), TimeZone).DateTime);

    // Npgsql only writes UTC values to timestamp with time zone
    public static DateTimeOffset GetStart(DateOnly day) =>
        new(TimeZoneInfo.ConvertTimeToUtc(day.ToDateTime(TimeOnly.MinValue), TimeZone), TimeSpan.Zero);
}
