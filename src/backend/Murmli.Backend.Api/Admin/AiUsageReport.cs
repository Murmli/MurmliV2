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
        var pricesNewestFirst = await context
            .Set<AiModelPrice>()
            .AsNoTracking()
            .Where(price => price.ValidFrom <= to)
            .OrderByDescending(price => price.ValidFrom)
            .ToListAsync(cancellationToken);
        var pricesByModel = pricesNewestFirst.ToLookup(price => price.Model);
        var groups = usages
            .OrderBy(usage => usage.Model, StringComparer.Ordinal)
            .ThenBy(usage => usage.ActionKind, StringComparer.Ordinal)
            .Select(usage =>
            {
                var cost = FindCost(pricesByModel[usage.Model], usage.Day, usage.InputTokens, usage.OutputTokens);
                var sum = new AiUsageSumResponse(usage.Answers, usage.InputTokens, usage.OutputTokens, cost, cost is not null);
                return (usage.Day, Group: new AiUsageGroupResponse(usage.Model, usage.ActionKind, sum));
            })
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

    // Not rounded, that happens only where the costs are shown
    private static decimal? FindCost(IEnumerable<AiModelPrice> pricesNewestFirst, DateOnly day, long inputTokens, long outputTokens) =>
        pricesNewestFirst.FirstOrDefault(price => price.ValidFrom <= day) is { } price
            ? (inputTokens * price.InputPerMillionTokens + outputTokens * price.OutputPerMillionTokens) / 1_000_000
            : null;

    private static AiUsageSumResponse Sum(IEnumerable<AiUsageGroupResponse> groups)
    {
        var sums = groups.Select(group => group.Sum).ToList();
        return new AiUsageSumResponse(
            sums.Sum(sum => sum.Answers),
            sums.Sum(sum => sum.InputTokens),
            sums.Sum(sum => sum.OutputTokens),
            sums.Count > 0 && sums.All(sum => sum.Cost is null) ? null : sums.Sum(sum => sum.Cost),
            sums.All(sum => sum.IsCostComplete)
        );
    }
}
