using System.Net;
using System.Net.Http.Headers;
using System.Text.Json.Nodes;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Cleanup;
using OpenTelemetry.Logs;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Subscriptions;

public class RevenueCatCustomerRemovalTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string OtherAuthUserId = "AuthUser0000000000000000000002";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task DeleteMe_AccountIsOnlyAnAlias_RemovesItsCustomerAndLeavesANote(bool findsAliases)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.FindsAliases = findsAliases;
        api.RevenueCat.Customers[AnonymousId] = new(AnonymousId, [$"{accountId}"], [CreateSubscription("sub1", 0, 30)]);
        await RefreshAsync(api, AuthUserId);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));

        Assert.Empty(api.RevenueCat.Customers);
        Assert.Empty(await ReadSubscriptionsAsync(api));
        Assert.Equal(accountId, Assert.Single(await ReadDeletionsAsync(api)).AccountId);
    }

    [Fact]
    public async Task DeleteMe_NeverSubscribed_LeavesNoNote()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(AuthUserId);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));

        Assert.Empty(await ReadDeletionsAsync(api));
    }

    [Fact]
    public async Task DeleteMe_SearchFindsCustomerOfAnotherAccount_KeepsIt()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.FindsAliases = false;
        api.RevenueCat.Customers[$"{otherAccountId}"] = new($"{otherAccountId}", [$"{accountId}"], []);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));

        Assert.Equal([$"{otherAccountId}"], api.RevenueCat.Customers.Keys);
    }

    [Fact]
    public async Task DeleteMe_Subscribed_HasLeftTheNoteWhenItAsksRevenueCat()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await SubscribeAsync(api);
        List<RevenueCatDeletion> deletionsDuringTheRequest = [];
        api.RevenueCat.BeforeAnswer = async _ => deletionsDuringTheRequest = await ReadDeletionsAsync(api);

        await api.DeleteMeAsync(AuthUserId);

        Assert.Equal(accountId, Assert.Single(deletionsDuringTheRequest).AccountId);
    }

    [Theory]
    [InlineData("423")]
    [InlineData("429")]
    [InlineData("500")]
    [InlineData("403")]
    // The search answers so if the project is wrong
    [InlineData("404")]
    [InlineData("unreachable")]
    [InlineData("tooSlow")]
    public async Task DeleteMe_RevenueCatFails_KeepsAccountMarkedAndAllowsRetryWithSameToken(string failure)
    {
        const string revenueCatContent = "ContentOfRevenueCat";
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["RevenueCat:RequestTimeout"] = failure == "tooSlow" ? "00:00:02" : "00:00:20" },
            logRecords: logRecords
        );
        var accountId = await SubscribeAsync(api);
        if (failure == "tooSlow")
        {
            api.RevenueCat.BeforeAnswer = _ => Task.Delay(Timeout.InfiniteTimeSpan, TestContext.Current.CancellationToken);
        }

        api.RevenueCat.Failure = _ =>
            failure switch
            {
                "unreachable" => throw new HttpRequestException(revenueCatContent),
                "tooSlow" => null,
                _ => new HttpResponseMessage(Enum.Parse<HttpStatusCode>(failure)) { Content = new StringContent(revenueCatContent) },
            };

        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(AuthUserId));

        Assert.Empty(api.AuthService.Requests);
        Assert.Equal([accountId], await ReadMarkedAccountIdsAsync(api));
        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "RevenueCatRequestFailed");
        Assert.DoesNotContain(logRecords, logRecord => TestTelemetry.Describe(logRecord).Contains(revenueCatContent, StringComparison.Ordinal));
        api.RevenueCat.BeforeAnswer = null;
        api.RevenueCat.Failure = null;
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));
        Assert.Empty(api.RevenueCat.Customers);
        Assert.Single(api.AuthService.Requests);
        Assert.Empty(await ReadMarkedAccountIdsAsync(api));
    }

    [Theory]
    [InlineData(HttpStatusCode.NotFound)]
    [InlineData(HttpStatusCode.Locked)]
    public async Task DeleteMe_RevenueCatFailsForACustomerTheSearchFinds_KeepsAccountMarkedAndAllowsRetry(HttpStatusCode statusCode)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.FindsAliases = false;
        api.RevenueCat.Customers[AnonymousId] = new(AnonymousId, [$"{accountId}"], []);
        api.RevenueCat.Failure = request =>
            Uri.UnescapeDataString(request.RequestUri!.AbsolutePath).EndsWith(AnonymousId, StringComparison.Ordinal)
                ? new HttpResponseMessage(statusCode)
                : null;

        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(AuthUserId));

        Assert.Empty(api.AuthService.Requests);
        Assert.Equal([accountId], await ReadMarkedAccountIdsAsync(api));
        api.RevenueCat.Failure = null;
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));
        Assert.Empty(api.RevenueCat.Customers);
        Assert.Empty(await ReadMarkedAccountIdsAsync(api));
    }

    [Fact]
    public async Task GetMe_RevenueCatFailedDuringTheDeletion_CompletesItOnceRevenueCatAnswers()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await SubscribeAsync(api);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.Locked);
        await api.DeleteMeAsync(AuthUserId);

        Assert.Equal(HttpStatusCode.Unauthorized, await SignInAsync(api));

        Assert.Empty(api.AuthService.Requests);
        Assert.Equal([accountId], await ReadMarkedAccountIdsAsync(api));
        api.RevenueCat.Failure = null;
        Assert.Equal(HttpStatusCode.Unauthorized, await SignInAsync(api));
        Assert.Empty(api.RevenueCat.Customers);
        Assert.Single(api.AuthService.Requests);
        Assert.Empty(await ReadMarkedAccountIdsAsync(api));
    }

    [Fact]
    public async Task DeleteMe_RevenueCatFailsForAMember_HasAlreadyEndedTheMembership()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        await SharingSteps.AddMemberAsync(api, owner, member, boardId);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.Locked);

        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(member.AuthUserId));

        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).AccountId);
        Assert.Empty(api.AuthService.Requests);
    }

    [Fact]
    public async Task RunAsync_RevenueCatFailsForOneAccount_CleanupCompletesTheOther()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.Locked);
        await api.DeleteMeAsync(AuthUserId);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await api.DeleteMeAsync(OtherAuthUserId);
        api.RevenueCat.Failure = request =>
            request.RequestUri!.ToString().Contains($"{accountId}", StringComparison.Ordinal) ? new HttpResponseMessage(HttpStatusCode.Locked) : null;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(11));

        await RunCleanupAsync(api);

        Assert.Equal([accountId], await ReadMarkedAccountIdsAsync(api));
        Assert.Single(api.AuthService.Requests);
        api.RevenueCat.Failure = null;
        await RunCleanupAsync(api);
        Assert.Empty(await ReadMarkedAccountIdsAsync(api));
        Assert.Equal(2, api.AuthService.Requests.Count);
    }

    [Fact]
    public async Task DeleteMe_RefreshStoresTheFirstSubscriptionMeanwhile_LeavesANote()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var administration = new DatabaseAdministration(connectionString);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        Task<PurchaseReport> report;
        Task<HttpStatusCode> deletion;
        // The refresh already holds the account when the lock on its balance stops it
        await using (await administration.LockCreditBalanceAsync(accountId))
        {
            report = ReportPurchaseAsync(api, AuthUserId);
            await administration.WaitForLockWaitersAsync(1);
            deletion = api.DeleteMeAsync(AuthUserId);
            await administration.WaitForLockWaitersAsync(2);
        }

        Assert.Equal(HttpStatusCode.OK, (await report).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        Assert.Equal(accountId, Assert.Single(await ReadDeletionsAsync(api)).AccountId);
        Assert.Empty(await ReadSubscriptionsAsync(api));
    }

    // A renewal in the store creates the customer again
    [Theory]
    [InlineData("RENEWAL", "app_user_id")]
    [InlineData("RENEWAL", "original_app_user_id")]
    [InlineData("RENEWAL", "aliases")]
    [InlineData("TRANSFER", "transferred_from")]
    [InlineData("TRANSFER", "transferred_to")]
    public async Task RunAsync_EventNamesDeletedAccount_RemovesItsCustomerAgainAndRenewsTheNote(string type, string field)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await DeleteSubscribedAccountAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromDays(2));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        JsonNode value = field.EndsWith("app_user_id", StringComparison.Ordinal) ? $"{accountId}" : new JsonArray(AnonymousId, $"{accountId}");
        (string, JsonNode?)[] fields = field == "app_user_id" ? [(field, value)] : [("app_user_id", AnonymousId), (field, value)];
        await SendEventAsync(api, CreateEvent("event1", type, fields));
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.Locked);
        await RunAsync(api);
        Assert.Single(api.RevenueCat.Customers);
        Assert.Equal(Start, Assert.Single(await ReadDeletionsAsync(api)).DeletedAt);
        api.RevenueCat.Failure = null;
        api.TimeProvider.Advance(TimeSpan.FromSeconds(30));

        await RunAsync(api);

        Assert.Empty(api.RevenueCat.Customers);
        Assert.Equal(api.TimeProvider.GetUtcNow(), Assert.Single(await ReadDeletionsAsync(api)).DeletedAt);
        Assert.Empty(await ReadSubscriptionsAsync(api));
    }

    [Fact]
    public async Task RunAsync_OtherInstanceRemovesTheExpiredNoteMeanwhile_LeavesANewNote()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await DeleteSubscribedAccountAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromDays(3));
        await using var second = await ApiHost.StartAsync(
            connectionString,
            timeProvider: new FakeTimeProvider(api.TimeProvider.GetUtcNow().AddSeconds(1))
        );
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));
        var (started, answer) = api.RevenueCat.HoldNextAnswer();
        var run = RunAsync(api);
        await started;
        await RunAsync(second);
        Assert.Empty(await ReadDeletionsAsync(api));

        answer.SetResult();
        await run;

        Assert.Empty(api.RevenueCat.Customers);
        Assert.Equal(api.TimeProvider.GetUtcNow(), Assert.Single(await ReadDeletionsAsync(api)).DeletedAt);
    }

    [Fact]
    public async Task RunAsync_NoteExpired_RemovesItAndLeavesTheCustomerOfAnUnknownAccount()
    {
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords);
        var accountId = await DeleteSubscribedAccountAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromDays(3));
        await RunAsync(api);
        Assert.Single(await ReadDeletionsAsync(api));
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));

        await RunAsync(api);

        Assert.Empty(await ReadDeletionsAsync(api));
        Assert.Single(api.RevenueCat.Customers);
        var logRecord = Assert.Single(logRecords, record => record.EventId.Name == "RevenueCatCustomerUnknown");
        Assert.Equal(accountId, logRecord.Attributes!.ToDictionary()["UserId"]);
    }

    [Fact]
    public async Task RunAsync_EventNamesAccountBeingDeleted_ChangesNothingInTheBackendAndLetsTheDeletionComplete()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await SubscribeAsync(api);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.Locked);
        await api.DeleteMeAsync(AuthUserId);
        api.RevenueCat.Failure = null;
        var subscriptions = await ReadSubscriptionsAsync(api);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        api.RevenueCat.ClearRequests();
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));

        await RunAsync(api);

        Assert.Equivalent(subscriptions, await ReadSubscriptionsAsync(api), strict: true);
        Assert.Equal([accountId], await ReadMarkedAccountIdsAsync(api));
        Assert.StartsWith("DELETE ", Assert.Single(api.RevenueCat.Requests));
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));
    }

    [Fact]
    public async Task RunAsync_EventNamesOnlyAnonymousIds_AsksRevenueCatForNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await DeleteSubscribedAccountAsync(api);
        api.RevenueCat.Customers[AnonymousId] = new(AnonymousId, [$"{accountId}"], []);
        api.RevenueCat.ClearRequests();
        await SendEventAsync(
            api,
            CreateEvent("event1", "RENEWAL", ("app_user_id", AnonymousId), ("original_app_user_id", AnonymousId), ("aliases", new JsonArray(AnonymousId)))
        );

        await RunAsync(api);

        Assert.Empty(api.RevenueCat.Requests);
        Assert.Null(Assert.Single(await ReadEventsAsync(api)).NextAttemptAt);
    }

    private static async Task<Guid> DeleteSubscribedAccountAsync(ApiHost api)
    {
        var accountId = await SubscribeAsync(api);
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(AuthUserId));
        return accountId;
    }

    private static async Task<Guid> SubscribeAsync(ApiHost api)
    {
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        return accountId;
    }

    private static async Task<HttpStatusCode> SignInAsync(ApiHost api)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/v1/users/me");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(AuthUserId));
        using var response = await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
        return response.StatusCode;
    }

    private static Task RunCleanupAsync(ApiHost api) =>
        api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

    private static Task<List<Guid>> ReadMarkedAccountIdsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context
                .Users.Where(user => user.DeletionStartedAt != null)
                .Select(user => user.Id)
                .ToListAsync(TestContext.Current.CancellationToken)
        );
}
