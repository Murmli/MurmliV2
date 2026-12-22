using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Subscriptions;

[Collection<TelemetryCollection>]
public class SubscriptionTelemetryTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    // Only the real handler creates spans and logs of a request, a stub in its place proves nothing
    [Fact]
    public async Task RefreshAndDeletion_OverHttp_ShowNeitherPathNorPurchaseData()
    {
        var receivedTraceParents = new List<string?>();
        // ASP.NET Core as the other side would record the path in its own spans
        using var server = StartServer(receivedTraceParents, out var address);
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        Guid accountId;
        await using (
            var api = await ApiHost.StartAsync(
                postgres.CreateDatabaseConnectionString(),
                new Dictionary<string, string?> { ["RevenueCat:BaseAddress"] = $"{address}/v2/" },
                activities: activities,
                logRecords: logRecords,
                metricSnapshots: metricSnapshots,
                usesRealRevenueCatHandler: true
            )
        )
        {
            accountId = await api.GetMeAsync(AuthUserId);
            Assert.True(await RefreshAsync(api, AuthUserId));
            await SendEventAsync(api, CreateEvent("SecretEvent1", "INITIAL_PURCHASE", ("app_user_id", $"{accountId}")));
            await SendEventAsync(api, CreateEvent("SecretEvent2", "SECRET_TYPE", ("app_user_id", $"{accountId}")));
            await RunAsync(api);
            Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));
            using var contrastClient = new HttpClient();
            using var response = await contrastClient.GetAsync($"{address}/contrast/{accountId}", TestContext.Current.CancellationToken);
            api.FlushMetrics();
        }

        Assert.Equal([null, null, null, null], receivedTraceParents.Take(4));
        var outgoing = Assert.Single(activities, activity =>
            activity.Source.Name == "System.Net.Http" && TestTelemetry.Describe(activity).Contains(address, StringComparison.Ordinal)
        );
        Assert.Contains("/contrast/", TestTelemetry.Describe(outgoing));
        string[] forbiddenTexts = ["SecretSubscription", "prodtest", "98765.4321", "SecretEvent", "SECRET_TYPE", "customers/", "sandbox", "123.45"];
        Assert.All(activities.Select(TestTelemetry.Describe).Concat(logRecords.Select(TestTelemetry.Describe)), description =>
            AssertCarriesNone(description, forbiddenTexts)
        );
        Assert.All(metricSnapshots.Select(TestTelemetry.Describe), description =>
            AssertCarriesNone(description, [.. forbiddenTexts, $"{accountId}"])
        );
        Assert.Equal(
            new Dictionary<string, long> { ["INITIAL_PURCHASE|processed"] = 1, ["unknown|processed"] = 1 },
            TestMetrics.SumByTags(
                metricSnapshots,
                "murmli.billing.revenuecat.events.processed",
                "murmli.billing.revenuecat.event.type",
                "murmli.billing.revenuecat.event.outcome"
            )
        );
    }

    private static void AssertCarriesNone(string description, string[] forbiddenTexts) =>
        Assert.All(forbiddenTexts, text => Assert.DoesNotContain(text, description, StringComparison.Ordinal));

    private static HttpListener StartServer(List<string?> receivedTraceParents, out string address)
    {
        using var portFinder = new TcpListener(IPAddress.Loopback, 0);
        portFinder.Start();
        address = $"http://127.0.0.1:{((IPEndPoint)portFinder.LocalEndpoint).Port}";
        portFinder.Stop();
        var server = new HttpListener();
        server.Prefixes.Add($"{address}/");
        server.Start();
        _ = AnswerAsync();
        return server;

        async Task AnswerAsync()
        {
            while (server.IsListening)
            {
                var context = await server.GetContextAsync();
                receivedTraceParents.Add(context.Request.Headers["traceparent"]);
                context.Response.ContentType = "application/json";
                var answer = new JsonObject { ["items"] = new JsonArray(CreateSubscription("SecretSubscription", 0, 30)), ["next_page"] = null };
                context.Response.Close(Encoding.UTF8.GetBytes(answer.ToJsonString()), willBlock: true);
            }
        }
    }
}
