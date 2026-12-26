using System.Diagnostics;
using System.Globalization;
using System.Net;
using System.Text;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AiModelPriceTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task WritePrice_StoredRejectedAndConflictingPrices_WritesValuesOnlyToSensitiveSqlParameters(bool recordSensitiveData)
    {
        const string model = "test-model-918273645";
        var added = new AiModelPriceState(new DateOnly(2026, 2, 10), 11111.110001m, 21212.120002m);
        var corrected = new AiModelPriceState(new DateOnly(2026, 3, 20), 31313.130003m, 41414.140004m);
        var conflicting = new AiModelPriceState(new DateOnly(2026, 4, 30), 51515.150005m, 61616.160006m);
        var failing = new AiModelPriceState(new DateOnly(2026, 5, 15), 71717.170007m, 81818.180008m);
        var notAllowed = new AiModelPriceState(new DateOnly(2026, 6, 25), -91919.190009m, 12121.2100010m);
        const string textAmount = "13131.310011";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        var administration = new DatabaseAdministration(connectionString);
        await using (
            var api = await ApiHost.StartAsync(
                connectionString,
                new Dictionary<string, string?> { ["Telemetry:RecordSensitiveData"] = recordSensitiveData ? "true" : "false" },
                activities: activities,
                logRecords: logRecords,
                metricSnapshots: metricSnapshots
            )
        )
        {
            var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
            var price = await admin.AddPriceAsync(model, added);
            await AssertAnswerAsync(admin.PostPriceAsync(model, conflicting with { ValidFrom = added.ValidFrom }), HttpStatusCode.Conflict);
            await AssertAnswerAsync(admin.PutPriceAsync(price.Id, corrected, conflicting), HttpStatusCode.Conflict);
            await AssertAnswerAsync(admin.PostPriceAsync(model, notAllowed), HttpStatusCode.BadRequest);
            await AssertAnswerAsync(
                admin.SendPriceAsync(
                    HttpMethod.Put,
                    price.Id,
                    new StringContent($$$"""{"state":{"inputPerMillionTokens":"{{{textAmount}}}"}}""", Encoding.UTF8, "application/json")
                ),
                HttpStatusCode.BadRequest
            );
            Task<HttpResponseMessage>[] corrections;
            await using (await administration.LockAiModelPriceRowAsync(price.Id))
            {
                corrections = [admin.PutPriceAsync(price.Id, corrected, added), admin.PutPriceAsync(price.Id, conflicting, added)];
                await administration.WaitForLockWaitersAsync(corrections.Length);
            }

            using var firstCorrection = await corrections[0];
            using var secondCorrection = await corrections[1];
            Assert.Equal(
                [HttpStatusCode.OK, HttpStatusCode.Conflict],
                new[] { firstCorrection.StatusCode, secondCorrection.StatusCode }.Order()
            );
            var current = Assert.Single((await admin.ReadPricesAsync()).Prices).State;
            await administration.FailWritesAsync("ai.model_prices", "UPDATE", "true", PostgresErrorCodes.RaiseException);
            await AssertAnswerAsync(admin.PutPriceAsync(price.Id, failing, current), HttpStatusCode.InternalServerError);
            await AssertAnswerAsync(admin.DeletePriceAsync(price.Id, current), HttpStatusCode.NoContent);
            api.FlushMetrics();
        }

        string[] sensitiveValues =
        [
            model,
            textAmount,
            .. new[] { added, corrected, conflicting, failing, notAllowed }
                .SelectMany(state => new[] { state.InputPerMillionTokens, state.OutputPerMillionTokens })
                .Select(amount => amount.ToString(CultureInfo.InvariantCulture)),
        ];
        Assert.Contains(activities, activity =>
            activity.GetTagItem("db.query.text") is string statement && statement.Contains("ai.model_price_changes")
        );
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoSensitiveValue);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoSensitiveValue);
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.All(
            logRecords.Where(logRecord => logRecord.CategoryName != DatabaseCommandCategory).Select(TestTelemetry.Describe),
            AssertCarriesNoSensitiveValue
        );
        var commandLogs = logRecords
            .Where(logRecord => logRecord.CategoryName == DatabaseCommandCategory)
            .Select(TestTelemetry.Describe)
            .ToList();
        Assert.Contains(commandLogs, commandLog => commandLog.Contains("INSERT INTO ai.model_price_changes"));
        if (recordSensitiveData)
        {
            Assert.Contains(commandLogs, commandLog => commandLog.Contains(model));
        }
        else
        {
            Assert.All(commandLogs, AssertCarriesNoSensitiveValue);
        }

        void AssertCarriesNoSensitiveValue(string text) =>
            Assert.All(sensitiveValues, value => Assert.DoesNotContain(value, text, StringComparison.Ordinal));
    }

    private static async Task AssertAnswerAsync(Task<HttpResponseMessage> request, HttpStatusCode expected)
    {
        using var response = await request;
        Assert.Equal(expected, response.StatusCode);
    }
}
