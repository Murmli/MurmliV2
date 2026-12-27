using System.Diagnostics;
using System.Net;
using System.Text;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AiKeyTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task ChangeKeys_StoredRefusedConflictingAndFailedKeys_LeavesNoWholeKeyAnywhere(bool recordSensitiveData)
    {
        const string added = "test-key-918273645-added";
        const string refused = "test-key-918273645-refused";
        const string conflicting = "test-key-918273645-conflicting";
        const string failing = "test-key-918273645-failing";
        const string malformed = "test-key-918273645-malformed";
        const string name = "test-name-546372819";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var answers = new List<string>();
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
            var keyIds = await admin.ReadKeyIdsAsync();
            api.AiProvider.KeyTestAnswer = (request, _) =>
                Task.FromResult(
                    request.ApiKey == refused
                        ? AiProviderHttpMessageHandler.CreateError(401, "authentication_error", $"The key {refused} is unknown.")
                        : AiProviderHttpMessageHandler.CreateModelList()
                );
            Assert.Equal(HttpStatusCode.BadRequest, await RecordAnswerAsync(admin.PostKeyAsync(name, refused, keyIds)));
            Assert.Equal(HttpStatusCode.BadRequest, await RecordAnswerAsync(admin.PostKeyAsync($"{name} {conflicting}", conflicting, keyIds)));
            Assert.Equal(
                HttpStatusCode.BadRequest,
                await RecordAnswerAsync(
                    admin.SendKeyAsync(
                        HttpMethod.Post,
                        new StringContent($$"""{"key":"{{malformed}}","expectedKeyIds":"{{malformed}}"}""", Encoding.UTF8, "application/json")
                    )
                )
            );
            Assert.Equal(HttpStatusCode.OK, await RecordAnswerAsync(admin.PostKeyAsync(name, added, keyIds)));
            Assert.Equal(HttpStatusCode.Conflict, await RecordAnswerAsync(admin.PostKeyAsync(name, conflicting, keyIds)));
            keyIds = await admin.ReadKeyIdsAsync();
            Task<HttpResponseMessage>[] changes;
            await using (await administration.LockAiKeyListsAsync())
            {
                changes = [admin.PostKeyAsync(name, conflicting, keyIds), admin.MoveKeyAsync(keyIds[1], 1, keyIds)];
                await administration.WaitForLockWaitersAsync(changes.Length);
            }

            var statuses = await Task.WhenAll(changes.Select(RecordAnswerAsync));
            Assert.Single(statuses, HttpStatusCode.Conflict);
            Assert.Single(statuses, status => status is HttpStatusCode.OK or HttpStatusCode.NoContent);
            keyIds = await admin.ReadKeyIdsAsync();
            await administration.FailWritesAsync("ai.provider_keys", "INSERT", "true", PostgresErrorCodes.RaiseException);
            Assert.Equal(HttpStatusCode.InternalServerError, await RecordAnswerAsync(admin.PostKeyAsync(name, failing, keyIds)));
            Assert.Equal(HttpStatusCode.OK, await RecordAnswerAsync(admin.SendKeyAsync(HttpMethod.Get, content: null)));
            api.TimeProvider.Advance(TimeSpan.FromMinutes(2));
            await ItemRefinementSteps.CreateRawItemAsync(api);
            api.AiProvider.Answer = (request, _) =>
                Task.FromResult(AiProviderHttpMessageHandler.CreateError(401, "authentication_error", $"The key {request.ApiKey} is unknown."));
            await ItemRefinementSteps.RunAsync(api);
            Assert.Contains(added, api.AiProvider.Requests.Where(request => request.Path == "/v1/messages").Select(request => request.ApiKey));
            api.FlushMetrics();
        }

        string[] wholeKeys = [added, refused, conflicting, failing, malformed, .. ApiHost.AiProviderApiKeys.Split(',')];
        Assert.All(answers, AssertCarriesNoWholeKey);
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoWholeKey);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoWholeKey);
        Assert.All(logRecords.Select(TestTelemetry.Describe), AssertCarriesNoWholeKey);
        Assert.Contains(logRecords, logRecord => logRecord.EventId.Name == "AiCallRejected");
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.Contains(activities, activity => activity.GetTagItem("url.full") is string url && url.Contains("/v1/models"));
        foreach (var key in wholeKeys)
        {
            Assert.Empty(await administration.FindTablesContainingAsync(key));
        }

        Assert.Equal(["ai.provider_key_changes", "ai.provider_keys"], (await administration.FindTablesContainingAsync(name)).Order());
        var logsWithName = logRecords.Where(logRecord => TestTelemetry.Describe(logRecord).Contains(name)).ToList();
        Assert.Equal(recordSensitiveData, logsWithName.Count > 0);
        Assert.All(logsWithName, logRecord => Assert.Equal(DatabaseCommandCategory, logRecord.CategoryName));

        void AssertCarriesNoWholeKey(string text) => Assert.All(wholeKeys, key => Assert.DoesNotContain(key, text, StringComparison.Ordinal));

        async Task<HttpStatusCode> RecordAnswerAsync(Task<HttpResponseMessage> change)
        {
            using var response = await change;
            answers.Add($"{response} {await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)}");
            return response.StatusCode;
        }
    }
}
