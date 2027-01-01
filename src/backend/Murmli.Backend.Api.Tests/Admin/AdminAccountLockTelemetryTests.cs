using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AdminAccountLockTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task AccountLockEndpoints_StoredRefusedAndFailed_WriteNeitherReasonsNorNamesNorAccountsIntoUrls(bool recordSensitiveData)
    {
        const string reason = "sentinel reason 4711";
        string[] names = ["Sentinel Nightingale", "Sentinel Woodpecker"];
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        var connectionString = postgres.CreateDatabaseConnectionString();
        Guid accountId;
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
            await admin.SetDisplayNameAsync(names[0]).SucceedAsync();
            accountId = (await AdminAccountSteps.SignInAsync(api, names[1])).AccountId;
            await admin.ChangeAccountLockAsync(accountId, isLocked: true, reason).SucceedAsync();
            await admin.ChangeAccountLockAsync(accountId, isLocked: true, reason).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AccountLockChanged);
            await new DatabaseAdministration(connectionString).FailWritesAsync(
                "identity.account_lock_changes",
                "INSERT",
                "true",
                PostgresErrorCodes.RaiseException
            );
            using (var response = await admin.ChangeAccountLockAsync(accountId, isLocked: false, reason))
            {
                Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
            }

            var change = Assert.Single((await admin.ReadAccountLockAsync(accountId)).Changes);
            Assert.Equal((reason, names[0]), (change.Reason, change.ChangedBy));
            Assert.Equal(names[1], Assert.Single(await admin.ReadLockedAccountsAsync()).DisplayName);
            api.FlushMetrics();
        }

        var requests = activities
            .Where(activity => activity.GetTagItem("url.path") is string path && path.StartsWith("/v1/admin/accounts", StringComparison.Ordinal))
            .ToList();
        Assert.Equal(
            [AdminAccountLockSteps.LockPath, AdminAccountLockSteps.ChangesPath, AdminAccountLockSteps.LockedPath],
            requests.Select(request => (string)request.GetTagItem("url.path")!).Distinct().Order(StringComparer.Ordinal)
        );
        Assert.All(requests, request => Assert.Null(request.GetTagItem("url.query")));
        Assert.All(requests, request => Assert.DoesNotContain(accountId.ToString(), TestTelemetry.Describe(request), StringComparison.OrdinalIgnoreCase));
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoSentinel);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoSentinel);
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.Equal(recordSensitiveData, logRecords.Any(logRecord => TestTelemetry.Describe(logRecord).Contains(reason, StringComparison.Ordinal)));
        // Names and reasons stand only in the parameters of the statements that write them
        Assert.All(
            logRecords
                .Where(logRecord => !recordSensitiveData || logRecord.CategoryName != DatabaseCommandCategory)
                .Select(TestTelemetry.Describe),
            AssertCarriesNoSentinel
        );

        void AssertCarriesNoSentinel(string text) =>
            Assert.All([reason, .. names], sentinel => Assert.DoesNotContain(sentinel, text, StringComparison.Ordinal));
    }
}
