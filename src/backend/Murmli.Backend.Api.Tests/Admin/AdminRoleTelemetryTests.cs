using System.Diagnostics;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using Npgsql;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;

namespace Murmli.Backend.Api.Tests.Admin;

[Collection<TelemetryCollection>]
public class AdminRoleTelemetryTests(PostgresFixture postgres)
{
    private const string DatabaseCommandCategory = "Microsoft.EntityFrameworkCore.Database.Command";

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task AdminRoleEndpoints_StoredRefusedAndFailed_WriteNoNamesAndNoAccountIntoUrls(bool recordSensitiveData)
    {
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
            await admin.ChangeAdminRoleAsync(accountId, isGranted: true).SucceedAsync();
            await admin.ChangeAdminRoleAsync(accountId, isGranted: true).FailAsync(HttpStatusCode.Conflict, TestProblemTypes.AdminRoleChanged);
            await new DatabaseAdministration(connectionString).FailWritesAsync(
                "identity.admin_role_changes",
                "INSERT",
                "true",
                PostgresErrorCodes.RaiseException
            );
            using (var response = await admin.ChangeAdminRoleAsync(accountId, isGranted: false))
            {
                Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
            }

            Assert.Equal(names[0], Assert.Single((await admin.ReadAdminRoleAsync(accountId)).Changes).ChangedBy);
            Assert.Equal(names, (await admin.ReadAdminsAsync()).Select(account => account.DisplayName));
            api.FlushMetrics();
        }

        var requests = activities
            .Where(activity => activity.GetTagItem("url.path") is string path && path.StartsWith("/v1/admin/accounts", StringComparison.Ordinal))
            .ToList();
        Assert.Equal(
            [AdminRoleSteps.RolePath, AdminRoleSteps.ChangesPath, AdminRoleSteps.AdminsPath],
            requests.Select(request => (string)request.GetTagItem("url.path")!).Distinct().Order(StringComparer.Ordinal)
        );
        Assert.All(requests, request => Assert.Null(request.GetTagItem("url.query")));
        Assert.All(requests, request => Assert.DoesNotContain(accountId.ToString(), TestTelemetry.Describe(request), StringComparison.OrdinalIgnoreCase));
        Assert.All(activities.Select(TestTelemetry.Describe), AssertCarriesNoName);
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), AssertCarriesNoName);
        Assert.Contains(logRecords, logRecord => logRecord.Exception is not null);
        // Only the change of the display name itself writes a name into the parameters of a statement
        Assert.All(
            logRecords
                .Where(logRecord => !recordSensitiveData || logRecord.CategoryName != DatabaseCommandCategory)
                .Select(TestTelemetry.Describe),
            AssertCarriesNoName
        );

        void AssertCarriesNoName(string text) => Assert.All(names, name => Assert.DoesNotContain(name, text, StringComparison.Ordinal));
    }
}
