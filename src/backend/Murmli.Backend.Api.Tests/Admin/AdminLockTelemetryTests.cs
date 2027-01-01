using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AdminLockTelemetryTests(PostgresFixture postgres)
{
    [Theory]
    [InlineData("ai", false)]
    [InlineData("ai", true)]
    [InlineData("account", false)]
    [InlineData("account", true)]
    public async Task LockEndpoints_StoredRefusedAndFailed_WriteNeitherReasonsNorNamesNorAccountsIntoUrls(string kind, bool recordSensitiveData)
    {
        var adminLock = kind == "ai" ? AdminLock.Ai : AdminLock.Account;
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
            await admin.ChangeLockAsync(adminLock, accountId, isLocked: true, reason).SucceedAsync();
            await admin
                .ChangeLockAsync(adminLock, accountId, isLocked: true, reason)
                .FailAsync(HttpStatusCode.Conflict, adminLock.ChangedProblemType);
            await new DatabaseAdministration(connectionString).FailWritesAsync(
                adminLock.ChangesTable,
                "INSERT",
                "true",
                PostgresErrorCodes.RaiseException
            );
            using (var response = await admin.ChangeLockAsync(adminLock, accountId, isLocked: false, reason))
            {
                Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
            }

            var change = Assert.Single((await admin.ReadLockAsync(adminLock, accountId)).Changes);
            Assert.Equal((reason, names[0]), (change.Reason, change.ChangedBy));
            Assert.Equal(names[1], Assert.Single(await admin.ReadLockedAccountsAsync(adminLock)).DisplayName);
            api.FlushMetrics();
        }

        var requests = activities
            .Where(activity => activity.GetTagItem("url.path") is string path && path.StartsWith("/v1/admin/accounts", StringComparison.Ordinal))
            .ToList();
        Assert.Equal(
            [adminLock.LockPath, adminLock.ChangesPath, adminLock.ListPath],
            requests.Select(request => (string)request.GetTagItem("url.path")!).Distinct().Order(StringComparer.Ordinal)
        );
        Assert.All(requests, request => Assert.Null(request.GetTagItem("url.query")));
        Assert.All(requests, request => Assert.DoesNotContain(accountId.ToString(), TestTelemetry.Describe(request), StringComparison.OrdinalIgnoreCase));
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        Assert.Equal(recordSensitiveData, logRecords.Any(logRecord => TestTelemetry.Describe(logRecord).Contains(reason, StringComparison.Ordinal)));
        TestTelemetry.AssertCarriesNone([reason, .. names], activities, metricSnapshots, logRecords, recordSensitiveData);
    }
}
