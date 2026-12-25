using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;

namespace Murmli.Backend.Api.Admin;

internal sealed class AiUsageReport(MurmliDbContext context)
{
    public async Task<AiUsageReportResponse> CreateAsync(DateOnly from, DateOnly to, CancellationToken cancellationToken = default)
    {
        var start = GermanCalendar.GetStart(from);
        var end = GermanCalendar.GetStart(to.AddDays(1));
        var usages = await context
            .Set<AiUsage>()
            .Where(usage => usage.AnsweredAt >= start && usage.AnsweredAt < end)
            .GroupBy(usage => new
            {
                Day = DateOnly.FromDateTime(
                    TimeZoneInfo.ConvertTimeBySystemTimeZoneId(usage.AnsweredAt.UtcDateTime, GermanCalendar.TimeZoneId)
                ),
                usage.Model,
                // Past the converter, which fails on an action kind a newer version has stored
                ActionKind = (string)(object)usage.ActionKind,
            })
            .Select(group => new
            {
                group.Key.Day,
                group.Key.Model,
                group.Key.ActionKind,
                Answers = group.LongCount(),
                InputTokens = group.Sum(usage => usage.InputTokens),
                OutputTokens = group.Sum(usage => usage.OutputTokens),
            })
            .ToListAsync(cancellationToken);
        var groups = usages
            .OrderBy(usage => usage.Model, StringComparer.Ordinal)
            .ThenBy(usage => usage.ActionKind, StringComparer.Ordinal)
            .Select(usage =>
                (
                    usage.Day,
                    Group: new AiUsageGroupResponse(
                        usage.Model,
                        usage.ActionKind,
                        new AiUsageSumResponse(usage.Answers, usage.InputTokens, usage.OutputTokens)
                    )
                )
            )
            .ToList();
        var groupsByDay = groups.ToLookup(entry => entry.Day, entry => entry.Group);
        return new AiUsageReportResponse(
            from,
            to,
            Sum(groups.Select(entry => entry.Group)),
            [
                .. Enumerable
                    .Range(from.DayNumber, to.DayNumber - from.DayNumber + 1)
                    .Select(DateOnly.FromDayNumber)
                    .Select(day => new AiUsageDayResponse(day, Sum(groupsByDay[day]), [.. groupsByDay[day]])),
            ],
            [
                .. groups
                    .GroupBy(entry => (entry.Group.Model, entry.Group.ActionKind), entry => entry.Group)
                    .Select(group => new AiUsageGroupResponse(group.Key.Model, group.Key.ActionKind, Sum(group))),
            ]
        );
    }

    private static AiUsageSumResponse Sum(IEnumerable<AiUsageGroupResponse> groups) =>
        groups.Aggregate(
            new AiUsageSumResponse(0, 0, 0),
            (total, group) =>
                new AiUsageSumResponse(
                    total.Answers + group.Sum.Answers,
                    total.InputTokens + group.Sum.InputTokens,
                    total.OutputTokens + group.Sum.OutputTokens
                )
        );
}
