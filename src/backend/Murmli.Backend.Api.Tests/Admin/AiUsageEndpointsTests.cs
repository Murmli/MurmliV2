using System.Globalization;
using System.Net;
using System.Text.Json.Nodes;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Admin;

public class AiUsageEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string UsagePath = "/v1/admin/ai/usage";

    private const string RefineShoppingListItem = "refineShoppingListItem";

    private static readonly AiUsageSumResponse NoUsage = new(0, 0, 0, Cost: 0, IsCostComplete: true);

    // The finest step of timestamp with time zone
    private static readonly TimeSpan Microsecond = TimeSpan.FromMicroseconds(1);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData("2026-01-15", "2026-01-14T23:00:00Z", "2026-01-15T23:00:00Z")]
    [InlineData("2026-07-15", "2026-07-14T22:00:00Z", "2026-07-15T22:00:00Z")]
    [InlineData("2026-03-29", "2026-03-28T23:00:00Z", "2026-03-29T22:00:00Z")]
    [InlineData("2026-10-25", "2026-10-24T22:00:00Z", "2026-10-25T23:00:00Z")]
    public async Task GetUsage_AnswersAroundGermanMidnight_CountsEachOnItsGermanDay(string germanDay, string startOfDay, string startOfNextDay)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var day = DateOnly.ParseExact(germanDay, "O", CultureInfo.InvariantCulture);
        var start = ParseInstant(startOfDay);
        var end = ParseInstant(startOfNextDay);
        await AddUsageAsync(start - Microsecond, inputTokens: 1, outputTokens: 2);
        await AddUsageAsync(start, inputTokens: 10, outputTokens: 20);
        await AddUsageAsync(end - Microsecond, inputTokens: 100, outputTokens: 200);
        await AddUsageAsync(end, inputTokens: 1000, outputTokens: 2000);

        var usageOfDay = await ReadUsageAsync(admin, GetPeriod(day, day));
        var usageAroundDay = await ReadUsageAsync(admin, GetPeriod(day.AddDays(-1), day.AddDays(1)));

        var sumOfDay = CreateUnpricedSum(2, 110, 220);
        Assert.Equal(sumOfDay, usageOfDay.Total);
        Assert.Equal(sumOfDay, Assert.Single(usageOfDay.Groups).Sum);
        Assert.Equal((day, sumOfDay), GetSums(Assert.Single(usageOfDay.Days)));
        Assert.Equal(
            [
                (day.AddDays(-1), CreateUnpricedSum(1, 1, 2)),
                (day, sumOfDay),
                (day.AddDays(1), CreateUnpricedSum(1, 1000, 2000)),
            ],
            usageAroundDay.Days.Select(GetSums)
        );
        Assert.Equal(CreateUnpricedSum(4, 1111, 2222), usageAroundDay.Total);
    }

    [Fact]
    public async Task GetUsage_SeveralModelsAndAnUnknownActionKind_ReturnsOnlySumsPerDayModelAndActionKind()
    {
        const string unknownActionKind = "actionOfNewerVersion";
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddUsageAsync(ParseInstant("2026-02-10T09:00:00Z"), 100, 10, model: "model-b");
        await AddUsageAsync(ParseInstant("2026-02-10T17:00:00Z"), 200, 20, model: "model-b");
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), 1000, 40, model: "model-a", actionKind: RefineShoppingListItem);
        await AddUsageAsync(ParseInstant("2026-02-12T12:00:00Z"), 4000, 80, model: "model-b", actionKind: unknownActionKind);
        await AddUsageAsync(ParseInstant("2026-02-12T13:00:00Z"), 8000, 160, model: "model-b");

        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, UsagePath + "?from=2026-02-10&to=2026-02-12");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(
            JsonNode
                .Parse(
                    $$"""
                    {
                      "from": "2026-02-10",
                      "to": "2026-02-12",
                      "total": { "answers": 5, "inputTokens": 13300, "outputTokens": 310, "cost": null, "isCostComplete": false },
                      "days": [
                        {
                          "day": "2026-02-10",
                          "sum": { "answers": 3, "inputTokens": 1300, "outputTokens": 70, "cost": null, "isCostComplete": false },
                          "groups": [
                            { "model": "model-a", "actionKind": "{{RefineShoppingListItem}}", "sum": { "answers": 1, "inputTokens": 1000, "outputTokens": 40, "cost": null, "isCostComplete": false } },
                            { "model": "model-b", "actionKind": "{{RefineShoppingListItem}}", "sum": { "answers": 2, "inputTokens": 300, "outputTokens": 30, "cost": null, "isCostComplete": false } }
                          ]
                        },
                        { "day": "2026-02-11", "sum": { "answers": 0, "inputTokens": 0, "outputTokens": 0, "cost": 0, "isCostComplete": true }, "groups": [] },
                        {
                          "day": "2026-02-12",
                          "sum": { "answers": 2, "inputTokens": 12000, "outputTokens": 240, "cost": null, "isCostComplete": false },
                          "groups": [
                            { "model": "model-b", "actionKind": "{{unknownActionKind}}", "sum": { "answers": 1, "inputTokens": 4000, "outputTokens": 80, "cost": null, "isCostComplete": false } },
                            { "model": "model-b", "actionKind": "{{RefineShoppingListItem}}", "sum": { "answers": 1, "inputTokens": 8000, "outputTokens": 160, "cost": null, "isCostComplete": false } }
                          ]
                        }
                      ],
                      "groups": [
                        { "model": "model-a", "actionKind": "{{RefineShoppingListItem}}", "sum": { "answers": 1, "inputTokens": 1000, "outputTokens": 40, "cost": null, "isCostComplete": false } },
                        { "model": "model-b", "actionKind": "{{unknownActionKind}}", "sum": { "answers": 1, "inputTokens": 4000, "outputTokens": 80, "cost": null, "isCostComplete": false } },
                        { "model": "model-b", "actionKind": "{{RefineShoppingListItem}}", "sum": { "answers": 3, "inputTokens": 8300, "outputTokens": 190, "cost": null, "isCostComplete": false } }
                      ]
                    }
                    """
                )!
                .ToJsonString(),
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task GetUsage_PeriodWithoutUsage_ReturnsZerosForEveryDay()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddUsageAsync(ParseInstant("2026-02-09T12:00:00Z"), 100, 10);
        await AddUsageAsync(ParseInstant("2026-02-12T12:00:00Z"), 100, 10);

        var usage = await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-11");

        Assert.Equal(NoUsage, usage.Total);
        Assert.Empty(usage.Groups);
        Assert.Equal([(new DateOnly(2026, 2, 10), NoUsage), (new DateOnly(2026, 2, 11), NoUsage)], usage.Days.Select(GetSums));
        Assert.All(usage.Days, day => Assert.Empty(day.Groups));
    }

    [Fact]
    public async Task GetUsage_PriceChanges_CountsEachAnswerWithThePriceOfItsGermanDay()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var dayOfChange = new DateOnly(2026, 2, 11);
        await AddPriceAsync(new DateOnly(2026, 2, 9), 1000, 2000);
        await AddPriceAsync(dayOfChange, 4000, 5000);
        await AddPriceAsync(new DateOnly(2026, 2, 13), 7000, 8000);
        var startOfChange = ParseInstant("2026-02-10T23:00:00Z");
        await AddUsageAsync(startOfChange - Microsecond, inputTokens: 100, outputTokens: 10);
        await AddUsageAsync(startOfChange, inputTokens: 100, outputTokens: 10);
        await AddUsageAsync(startOfChange.AddDays(1), inputTokens: 100, outputTokens: 10);

        var usage = await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-12");
        var usageOfDayOfChange = await ReadUsageAsync(admin, GetPeriod(dayOfChange, dayOfChange));

        Assert.Equal([0.12m, 0.45m, 0.45m], usage.Days.Select(day => day.Sum.Cost));
        var total = new AiUsageSumResponse(3, 300, 30, 1.02m, IsCostComplete: true);
        Assert.Equal(total, usage.Total);
        Assert.Equal(total, Assert.Single(usage.Groups).Sum);
        Assert.Equal(new AiUsageSumResponse(1, 100, 10, 0.45m, IsCostComplete: true), usageOfDayOfChange.Total);
    }

    [Fact]
    public async Task GetUsage_PriceMissingOrOnlyFromALaterDay_MarksCostsAsIncompleteOnEveryLevel()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddPriceAsync(new DateOnly(2026, 2, 1), 1000, 2000, model: "model-a");
        await AddPriceAsync(new DateOnly(2026, 2, 11), 4000, 5000, model: "model-b");
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), 100, 10, model: "model-a");
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), 100, 10, model: "model-b");
        await AddUsageAsync(ParseInstant("2026-02-11T12:00:00Z"), 100, 10, model: "model-a");
        await AddUsageAsync(ParseInstant("2026-02-11T12:00:00Z"), 100, 10, model: "model-b");
        await AddUsageAsync(ParseInstant("2026-02-12T12:00:00Z"), 100, 10, model: "model-c");

        var usage = await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-13");

        Assert.Equal((0.69m, false), GetCost(usage.Total));
        Assert.Equal([(0.12m, false), (0.57m, true), (null, false), (0, true)], usage.Days.Select(day => GetCost(day.Sum)));
        Assert.Equal([(0.12m, true), (null, false)], usage.Days[0].Groups.Select(group => GetCost(group.Sum)));
        Assert.Equal([(0.24m, true), (0.45m, false), (null, false)], usage.Groups.Select(group => GetCost(group.Sum)));
    }

    [Fact]
    public async Task GetUsage_PriceOfZero_CountsAsPrice()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddPriceAsync(new DateOnly(2026, 2, 1), 0, 0, model: "model-a");
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), 100, 10, model: "model-a");
        await AddUsageAsync(ParseInstant("2026-02-11T12:00:00Z"), 100, 10, model: "model-a");
        await AddUsageAsync(ParseInstant("2026-02-11T12:00:00Z"), 100, 10, model: "model-b");

        var usage = await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-11");

        Assert.Equal([(0, true), (0, false)], usage.Days.Select(day => GetCost(day.Sum)));
    }

    [Theory]
    [InlineData("model")]
    [InlineData("Model-a")]
    [InlineData("model-a-20260101")]
    public async Task GetUsage_PriceOfSimilarModel_DoesNotApply(string model)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddPriceAsync(new DateOnly(2026, 2, 1), 1000, 2000, model);
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), 100, 10, model: "model-a");

        Assert.Equal(CreateUnpricedSum(1, 100, 10), (await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-10")).Total);
    }

    [Fact]
    public async Task GetUsage_SmallAndLargeCosts_ReturnsThemUnrounded()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddPriceAsync(new DateOnly(2026, 2, 1), 0.000001m, 999_999.999999m);
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), inputTokens: 1, outputTokens: 0);
        await AddUsageAsync(ParseInstant("2026-02-11T12:00:00Z"), inputTokens: 1, outputTokens: 7_000_001);

        var usage = await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-11");

        Assert.Equal([0.000000000001m, 7_000_000.999993m], usage.Days.Select(day => day.Sum.Cost));
        Assert.Equal(7_000_000.999993_000001m, usage.Total.Cost);
    }

    [Fact]
    public async Task GetUsage_PriceCorrectedAndDeleted_ChangesCostsOfEarlierAnswers()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        await AddUsageAsync(ParseInstant("2026-02-10T12:00:00Z"), 100, 10, model: "model-a");
        var wrongState = new AiModelPriceState(new DateOnly(2026, 2, 10), 1000, 2000);
        var correctedState = wrongState with { InputPerMillionTokens = 4000 };
        var price = await admin.AddPriceAsync("model-a", wrongState);
        Assert.Equal((0.12m, true), await ReadCostAsync());

        using var correction = await admin.PutPriceAsync(price.Id, correctedState, wrongState);
        Assert.Equal(HttpStatusCode.OK, correction.StatusCode);
        Assert.Equal((0.42m, true), await ReadCostAsync());

        using var deletion = await admin.DeletePriceAsync(price.Id, correctedState);
        Assert.Equal(HttpStatusCode.NoContent, deletion.StatusCode);
        Assert.Equal((null, false), await ReadCostAsync());

        async Task<(decimal? Cost, bool IsComplete)> ReadCostAsync() =>
            GetCost((await ReadUsageAsync(admin, "?from=2026-02-10&to=2026-02-10")).Total);
    }

    [Theory]
    [InlineData("2026-01-31T22:59:59Z", "2026-01-02", "2026-01-31")]
    [InlineData("2026-01-31T23:00:00Z", "2026-01-03", "2026-02-01")]
    [InlineData("2026-07-01T21:59:59Z", "2026-06-02", "2026-07-01")]
    [InlineData("2026-07-01T22:00:00Z", "2026-06-03", "2026-07-02")]
    public async Task GetUsage_NoPeriod_ReturnsLast30DaysUpToTodayInGermany(string now, string expectedFrom, string expectedTo)
    {
        var timeProvider = new FakeTimeProvider(ParseInstant(now));
        await using var api = await ApiHost.StartAsync(connectionString, timeProvider: timeProvider);
        var admin = await SignInAdminAsync(api);
        await AddUsageAsync(timeProvider.GetUtcNow(), 100, 10);

        var usage = await ReadUsageAsync(admin, period: "");

        Assert.Equal((expectedFrom, expectedTo), (usage.From.ToString("O"), usage.To.ToString("O")));
        Assert.Equal(30, usage.Days.Count);
        Assert.Equal((usage.To, CreateUnpricedSum(1, 100, 10)), GetSums(usage.Days[^1]));
    }

    [Theory]
    [InlineData("2026-01-01", "2027-01-01", 366)]
    [InlineData("0001-01-01", "0001-01-02", 2)]
    [InlineData("9999-12-29", "9999-12-30", 2)]
    public async Task GetUsage_LongestAndOutermostPeriods_ListsEveryDayOnce(string from, string to, int expectedDayCount)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        var usage = await ReadUsageAsync(admin, $"?from={from}&to={to}");

        Assert.Equal((from, to), (usage.From.ToString("O"), usage.To.ToString("O")));
        Assert.Equal(Enumerable.Range(0, expectedDayCount).Select(usage.From.AddDays), usage.Days.Select(day => day.Day));
        Assert.Equal(usage.To, usage.Days[^1].Day);
    }

    [Theory]
    [InlineData("?from=2026-02-10")]
    [InlineData("?to=2026-02-10")]
    [InlineData("?from=2026-02-10&to=2026-02-09")]
    [InlineData("?from=2026-01-01&to=2027-01-02")]
    [InlineData("?from=9999-12-31&to=9999-12-31")]
    public async Task GetUsage_OneSidedReversedTooLongOrLastDay_ReturnsInvalidRequest(string period)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);

        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, UsagePath + period);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    private static DateTimeOffset ParseInstant(string instant) => DateTimeOffset.Parse(instant, CultureInfo.InvariantCulture);

    private static string GetPeriod(DateOnly from, DateOnly to) => $"?from={from:O}&to={to:O}";

    private static AiUsageSumResponse CreateUnpricedSum(long answers, long inputTokens, long outputTokens) =>
        new(answers, inputTokens, outputTokens, Cost: null, IsCostComplete: false);

    private static (decimal? Cost, bool IsComplete) GetCost(AiUsageSumResponse sum) => (sum.Cost, sum.IsCostComplete);

    private static (DateOnly Day, AiUsageSumResponse Sum) GetSums(AiUsageDayResponse day) => (day.Day, day.Sum);

    private static async Task<AiUsageReportResponse> ReadUsageAsync(SyncTestDevice admin, string period)
    {
        using var response = await admin.SendAuthorizedAsync(HttpMethod.Get, UsagePath + period);
        return await AdminSettingSteps.ReadAsync<AiUsageReportResponse>(response);
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private Task AddPriceAsync(DateOnly validFrom, decimal inputPerMillionTokens, decimal outputPerMillionTokens, string model = "model-a") =>
        new DatabaseAdministration(connectionString).AddAiModelPriceAsync(model, validFrom, inputPerMillionTokens, outputPerMillionTokens);

    private Task AddUsageAsync(
        DateTimeOffset answeredAt,
        long inputTokens,
        long outputTokens,
        string model = "model-a",
        string actionKind = RefineShoppingListItem
    ) => new DatabaseAdministration(connectionString).AddAiUsageAsync(answeredAt, model, actionKind, inputTokens, outputTokens);
}
