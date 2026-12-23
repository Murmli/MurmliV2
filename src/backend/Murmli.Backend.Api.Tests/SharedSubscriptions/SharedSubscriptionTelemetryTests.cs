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
    private const string ListName = "Hidden groceries";

    private const int UsedCredits = 1827364501;

    [Fact]
    public async Task Operations_NeverShowSecretsHashesNamesOrUsageAndNoAnswerShowsAnAccountId()
    {
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        var metricSnapshots = new List<MetricSnapshot>();
        SyncTestDevice payer;
        SyncTestDevice person;
        string secret;
        Guid invitationId;
        Guid withdrawnJoinId;
        Guid declinedJoinId;
        Guid expiredJoinId;
        Guid approvedJoinId;
        Guid memberId;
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
            var (requestId, withdrawalId) = (Guid.NewGuid(), Guid.NewGuid());
            withdrawnJoinId = (await person.RequestJoinValidAsync(secret)).JoinId;
            await person.WithdrawJoinAsync(withdrawnJoinId, withdrawalId).SucceedAsync();
            declinedJoinId = (await (await SyncTestDevice.SignInAsync(api)).RequestJoinValidAsync(secret)).JoinId;
            expiredJoinId = (await (await SyncTestDevice.SignInAsync(api)).RequestJoinValidAsync(secret)).JoinId;
            await AssertNoAnswerShowsAnAccountIdAsync(
                [payer.AccountId, person.AccountId],
                () => person.PreviewSubscriptionAsync(secret),
                () => person.RequestJoinAsync(secret, requestId),
                () => person.RequestJoinAsync(secret, requestId),
                () => person.RequestJoinAsync(secret, withdrawalId),
                () => person.WithdrawJoinAsync(withdrawnJoinId),
                () => person.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path),
                () => payer.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path),
                () => payer.GetSharedSubscriptionOverviewAsync(),
                () => payer.RevokeSubscriptionInvitationAsync(invitationId),
                () => person.PreviewSubscriptionAsync(secret),
                () => payer.PreviewSubscriptionAsync(new string('A', secret.Length)),
                () => payer.RequestJoinAsync(new string('A', secret.Length))
            );
            approvedJoinId = Assert.Single((await person.ReadSharedSubscriptionAsync()).Joins).JoinId;
            await AssertNoAnswerShowsAnAccountIdAsync(
                [payer.AccountId, person.AccountId],
                () => payer.DeclineJoinAsync(declinedJoinId),
                () => payer.ApproveJoinAsync(approvedJoinId),
                () => payer.ApproveJoinAsync(approvedJoinId),
                () => payer.GetSharedSubscriptionOverviewAsync(),
                () => person.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path)
            );
            memberId = Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Members).MemberId;
            await CreditSteps.DebitAsync(api, person.AccountId, "order", UsedCredits);
            await AssertNoAnswerShowsAnAccountIdAsync(
                [payer.AccountId, person.AccountId],
                () => payer.GetSharedSubscriptionOverviewAsync(),
                () => payer.SendAuthorizedAsync(HttpMethod.Get, "/v1/credits"),
                () => person.SendAuthorizedAsync(HttpMethod.Get, "/v1/credits"),
                () => payer.SendAuthorizedAsync(HttpMethod.Get, "/v1/credits/bookings"),
                () => person.SendAuthorizedAsync(HttpMethod.Get, "/v1/credits/bookings")
            );
            var listId = await CreateListAsync(api, payer, ListName);
            var (offeringId, acceptanceId) = (Guid.NewGuid(), Guid.NewGuid());
            await AssertNoAnswerShowsAnAccountIdAsync(
                [payer.AccountId, person.AccountId],
                () => payer.OfferListAsync(listId, offeringId),
                () => payer.OfferListAsync(listId, offeringId),
                () => person.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path),
                () => person.OfferListAsync(listId),
                () => person.DeclineOfferAsync(listId),
                () => person.AcceptOfferAsync(listId, acceptanceId),
                () => person.AcceptOfferAsync(listId, acceptanceId)
            );
            var removalId = Guid.NewGuid();
            await AssertNoAnswerShowsAnAccountIdAsync(
                [payer.AccountId, person.AccountId],
                () => payer.RemoveSubscriptionMemberAsync(memberId, removalId),
                () => payer.RemoveSubscriptionMemberAsync(memberId, removalId),
                () => payer.RemoveSubscriptionMemberAsync(memberId),
                () => person.LeaveSubscriptionAsync()
            );
            api.TimeProvider.Advance(TimeSpan.FromDays(2));
            await RunCleanupAsync(api);
            await RunCleanupAsync(api);
            await payer.LeaveSubscriptionAsync().SucceedAsync();
        }

        var created = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SharedSubscriptionInvitationCreated");
        Assert.Contains($"InvitationId={invitationId}", TestTelemetry.Describe(created));
        Assert.Equal(payer.AccountId, TestTelemetry.FindUserId(created));
        Assert.Equal(
            [
                ("requestSharedSubscriptionJoin", invitationId, null, null, null),
                ("withdrawSharedSubscriptionJoin", null, withdrawnJoinId, null, null),
                ("requestSharedSubscriptionJoin", invitationId, null, null, null),
                ("requestSharedSubscriptionJoin", invitationId, null, null, null),
                ("requestSharedSubscriptionJoin", invitationId, null, null, null),
                ("requestSharedSubscriptionJoin", null, null, null, "operationConflict"),
                ("withdrawSharedSubscriptionJoin", null, withdrawnJoinId, null, "sharedSubscriptionJoinNotOpen"),
                ("requestSharedSubscriptionJoin", null, null, null, "invitationNotFound"),
                ("declineSharedSubscriptionJoin", null, declinedJoinId, null, null),
                ("approveSharedSubscriptionJoin", null, approvedJoinId, null, null),
                ("approveSharedSubscriptionJoin", null, approvedJoinId, null, "sharedSubscriptionJoinNotOpen"),
                ("removeSharedSubscriptionMember", null, null, memberId, null),
                ("removeSharedSubscriptionMember", null, null, memberId, "memberNotFound"),
                ("leaveSharedSubscription", null, null, null, "notInSharedSubscription"),
                ("leaveSharedSubscription", null, null, null, null),
            ],
            logRecords
                .Where(logRecord => logRecord.EventId.Name == "SharedSubscriptionOperationCompleted")
                .Select(logRecord => logRecord.Attributes!.ToDictionary())
                .Select(attributes =>
                    (
                        (string?)attributes["OperationKind"],
                        (Guid?)attributes["InvitationId"],
                        (Guid?)attributes["JoinId"],
                        (Guid?)attributes["MemberId"],
                        (string?)attributes["Reason"]
                    )
                )
        );
        Assert.Equal(
            [("offerScopeToSharedSubscription", "scopeNotFound"), ("joinByOffer", "sharedSubscriptionOfferNotOpen")],
            logRecords
                .Where(logRecord => logRecord.EventId.Name == "SyncMembershipOperationRejected")
                .Select(logRecord => logRecord.Attributes!.ToDictionary())
                .Select(attributes => ((string?)attributes["OperationKind"], (string?)attributes["Reason"]))
        );
        var expired = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SharedSubscriptionJoinExpired");
        Assert.Equal(expiredJoinId, expired.Attributes!.ToDictionary()["JoinId"]);
        var dissolved = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "SharedSubscriptionDissolved");
        Assert.Equal(created.Attributes!.ToDictionary()["SharedSubscriptionId"], dissolved.Attributes!.ToDictionary()["SharedSubscriptionId"]);
        Assert.Contains("Reason=PayerLeft", TestTelemetry.Describe(dissolved));
        var hash = SHA256.HashData(Base64Url.DecodeFromChars(secret));
        Assert.All(
            activities
                .Select(TestTelemetry.Describe)
                .Concat(logRecords.Select(TestTelemetry.Describe))
                .Concat(metricSnapshots.Select(TestTelemetry.Describe)),
            description =>
                Assert.All(
                    [
                        secret,
                        Convert.ToHexString(hash),
                        Convert.ToBase64String(hash),
                        payer.DisplayName,
                        person.DisplayName,
                        ListName,
                        $"{UsedCredits}",
                    ],
                    hidden => Assert.DoesNotContain(hidden, description, StringComparison.OrdinalIgnoreCase)
                )
        );
    }

    private static async Task AssertNoAnswerShowsAnAccountIdAsync(Guid[] accountIds, params Func<Task<HttpResponseMessage>>[] requests)
    {
        foreach (var request in requests)
        {
            using var response = await request();
            var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
            Assert.All(accountIds, accountId => Assert.DoesNotContain(accountId.ToString(), body, StringComparison.OrdinalIgnoreCase));
        }
    }
}
