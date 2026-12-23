using System.Buffers.Text;
using System.Diagnostics;
using System.Security.Cryptography;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using OpenTelemetry.Metrics;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

[Collection<TelemetryCollection>]
public class SharedSubscriptionTelemetryTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    [Fact]
    public async Task Operations_NeverShowSecretsHashesOrNamesAndNoAnswerShowsAnAccountId()
    {
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        SyncTestDevice payer;
        SyncTestDevice person;
        string secret;
        Guid invitationId;
        await using (
            var api = await ApiHost.StartAsync(
                postgres.CreateDatabaseConnectionString(),
                activities: activities,
                logRecords: logRecords,
                metricSnapshots: metricSnapshots,
                usesRealAccountAccess: true
            )
        )
        {
            payer = await SignInPayerAsync(api);
            person = await SyncTestDevice.SignInAsync(api);
            var invitation = await payer.InviteToSubscriptionValidAsync();
            (secret, invitationId) = (invitation.GetSecret(), invitation.InvitationId);
            Func<Task<HttpResponseMessage>>[] requests =
            [
                () => person.PreviewSubscriptionAsync(secret),
                () => person.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path),
                () => payer.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path),
                () => payer.GetSharedSubscriptionOverviewAsync(),
                () => payer.RevokeSubscriptionInvitationAsync(invitationId),
                () => person.PreviewSubscriptionAsync(secret),
            ];
            foreach (var request in requests)
            {
                using var response = await request();
                var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
                Assert.DoesNotContain(payer.AccountId.ToString(), body, StringComparison.OrdinalIgnoreCase);
                Assert.DoesNotContain(person.AccountId.ToString(), body, StringComparison.OrdinalIgnoreCase);
            }
        }

        var created = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SharedSubscriptionInvitationCreated");
        Assert.Contains($"InvitationId={invitationId}", TestTelemetry.Describe(created));
        Assert.Equal(payer.AccountId, TestTelemetry.FindUserId(created));
        var hash = SHA256.HashData(Base64Url.DecodeFromChars(secret));
        Assert.All(
            activities
                .Select(TestTelemetry.Describe)
                .Concat(logRecords.Select(TestTelemetry.Describe))
                .Concat(metricSnapshots.Select(TestTelemetry.Describe)),
            description =>
                Assert.All(
                    [secret, Convert.ToHexString(hash), Convert.ToBase64String(hash), payer.DisplayName, person.DisplayName],
                    hidden => Assert.DoesNotContain(hidden, description, StringComparison.OrdinalIgnoreCase)
                )
        );
    }
}
