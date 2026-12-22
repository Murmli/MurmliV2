using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Subscriptions;

public class RevenueCatEventTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string OtherAuthUserId = "AuthUser0000000000000000000002";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    public static TheoryData<string?, string?> RejectedHeaders { get; } =
        new()
        {
            { null, "valid" },
            { "wrong", "valid" },
            { ApiHost.WebhookAuthorization + "x", "valid" },
            { ApiHost.WebhookAuthorization, null },
            { ApiHost.WebhookAuthorization, "t=1767225600" },
            { ApiHost.WebhookAuthorization, "garbage,,=,v1" },
            { ApiHost.WebhookAuthorization, "otherSecret" },
            { ApiHost.WebhookAuthorization, "otherBody" },
        };

    public static TheoryData<string> UnreadableContents { get; } =
        new(
            "",
            "\u0001binary",
            "[1]",
            """{"event":{}}""",
            """{"event":{"id":5}}""",
            """{"event":{"id":"a\u0000b"}}""",
            """{"event":{"id":"\ud800"}}""",
            "tooLongId",
            "invalidUtf8"
        );

    [Theory]
    [MemberData(nameof(RejectedHeaders))]
    public async Task ReceiveEvent_WrongAuthorizationOrSignature_IsRejectedAndNotStored(string? authorization, string? signature)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var body = CreateEvent("event1", "RENEWAL");
        var signatureHeader = signature switch
        {
            "valid" => Sign(body),
            "otherSecret" => Sign(body, "other-secret"),
            "otherBody" => Sign([.. body, 32]),
            _ => signature,
        };

        Assert.Equal(HttpStatusCode.Unauthorized, await SendEventAsync(api, body, authorization, signatureHeader));

        Assert.Empty(await ReadEventsAsync(api));
    }

    [Theory]
    [MemberData(nameof(UnreadableContents))]
    public async Task RunAsync_UnreadableContent_KeepsItAndGoesOnWithTheNextEvent(string content)
    {
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords);
        byte[] body = content switch
        {
            "invalidUtf8" => [0xff, 0x00, 0x7b],
            "tooLongId" => CreateEvent(new string('x', 3000), "RENEWAL"),
            _ => Encoding.UTF8.GetBytes(content),
        };
        Assert.Equal(HttpStatusCode.OK, await SendEventAsync(api, body));
        Assert.Equal(HttpStatusCode.OK, await SendEventAsync(api, CreateEvent("event1", "RENEWAL")));

        await RunAsync(api);
        await RunAsync(api);

        var events = await ReadEventsAsync(api);
        Assert.Equal(2, events.Count);
        Assert.Single(events, storedEvent => storedEvent is { EventId: null, NextAttemptAt: null } && storedEvent.Body!.SequenceEqual(body));
        Assert.Single(events, storedEvent => storedEvent is { EventId: "event1", NextAttemptAt: null, Body: null });
        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "RevenueCatEventUnreadable");
        Assert.DoesNotContain(logRecords, logRecord => logRecord.Exception is not null);
    }

    [Fact]
    public async Task ReceiveEvent_BodyTooLarge_IsRejected()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        Assert.Equal(HttpStatusCode.RequestEntityTooLarge, await SendEventAsync(api, new byte[300_000]));

        Assert.Empty(await ReadEventsAsync(api));
    }

    [Fact]
    public async Task ReceiveEvent_DatabaseUnavailable_AsksRevenueCatToDeliverAgain()
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["Database:MaxRetryCount"] = "0" });
        var administration = new DatabaseAdministration(connectionString);
        try
        {
            await administration.SetConnectionsAllowedAsync(false);

            Assert.Equal(HttpStatusCode.ServiceUnavailable, await SendEventAsync(api, CreateEvent("event1", "RENEWAL")));
        }
        finally
        {
            await administration.SetConnectionsAllowedAsync(true);
        }
    }

    [Fact]
    public async Task StartAsync_WebhookAuthorizationInBearerForm_FailsStartupValidation() =>
        await Assert.ThrowsAnyAsync<Exception>(() =>
            ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["RevenueCat:WebhookAuthorization"] = "Bearer value" })
        );

    [Fact]
    public async Task RunAsync_EventsDeliveredRepeatedlyOnTwoInstances_AsksOncePerEvent()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var second = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, revenueCat: api.RevenueCat);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        for (var index = 0; index < 30; index++)
        {
            await SendEventAsync(
                index % 2 == 0 ? api : second,
                CreateEvent($"event{index % 3}", "RENEWAL", ("app_user_id", $"{accountId}"), ("aliases", null))
            );
        }

        await Task.WhenAll(Enumerable.Range(0, 6).Select(index => RunAsync(index % 2 == 0 ? api : second)));
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));
        await RunAsync(api);

        Assert.Equal(["event0", "event1", "event2"], (await ReadEventsAsync(api)).Select(storedEvent => storedEvent.EventId).Order());
        Assert.Equal(3, api.RevenueCat.Requests.Count);
        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task RunAsync_RevenueCatUnavailable_KeepsEventAndTriesAgainWithGrowingDistance()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.InternalServerError);
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));
        var delays = new List<double>();
        for (var attempt = 0; attempt < 10; attempt++)
        {
            await RunAsync(api);
            var dueAt = Assert.Single(await ReadEventsAsync(api)).NextAttemptAt!.Value;
            delays.Add((dueAt - api.TimeProvider.GetUtcNow()).TotalSeconds);
            api.TimeProvider.SetUtcNow(dueAt);
        }

        Assert.Equal([30, 30, 60, 120, 240, 480, 960, 1920, 3600, 3600], delays);
        api.RevenueCat.Failure = null;
        await RunAsync(api);
        Assert.Null(Assert.Single(await ReadEventsAsync(api)).Body);
        Assert.True(await IsActiveAsync(api, accountId));
    }

    [Fact]
    public async Task RunAsync_RateLimited_EndsTheRunAndWaitsAsLongAsAsked()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.TooManyRequests)
        {
            Headers = { RetryAfter = new RetryConditionHeaderValue(TimeSpan.FromHours(2)) },
        };
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));
        await SendEventAsync(api, CreateEvent("event2", "RENEWAL", ("app_user_id", $"{accountId}")));

        await RunAsync(api);

        Assert.Single(api.RevenueCat.Requests);
        var events = await ReadEventsAsync(api);
        Assert.Single(events, storedEvent => storedEvent.NextAttemptAt == api.TimeProvider.GetUtcNow().AddHours(2));
        Assert.Single(events, storedEvent => storedEvent.NextAttemptAt == storedEvent.ReceivedAt);
    }

    [Fact]
    public async Task RunAsync_UnexpectedExceptionForOneEvent_GoesOnWithTheNextAndTriesItAgain()
    {
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateUnusableSubscription("sub1"));
        api.RevenueCat.SetSubscriptions(otherAccountId, CreateSubscription("sub2", 0, 30));
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL", ("app_user_id", $"{accountId}")));
        await SendEventAsync(api, CreateEvent("event2", "RENEWAL", ("app_user_id", $"{otherAccountId}")));

        await RunAsync(api);

        Assert.True(await IsActiveAsync(api, otherAccountId));
        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "RevenueCatProcessingInterrupted");
        Assert.Single(await ReadEventsAsync(api), storedEvent => storedEvent is { EventId: "event1", Body: not null, NextAttemptAt: not null });
    }

    [Fact]
    public async Task RunAsync_IdsInOtherFieldsAndForms_AsksForTheKnownAccountOnly()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await SendEventAsync(
            api,
            CreateEvent(
                "event1",
                "TYPE_ADDED_LATER",
                ("app_user_id", AnonymousId),
                ("original_app_user_id", $"{Guid.NewGuid()}"),
                ("aliases", new JsonArray(AnonymousId, $"{accountId}".ToUpperInvariant(), 5))
            )
        );

        await RunAsync(api);

        Assert.True(await IsActiveAsync(api, accountId));
        Assert.Equal(
            [$"GET /v2/projects/{RevenueCatHttpMessageHandler.ProjectId}/customers/{accountId}/subscriptions?limit=100"],
            api.RevenueCat.Requests
        );
    }

    [Fact]
    public async Task RunAsync_Transfer_RefreshesBothAccounts()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(5));
        api.RevenueCat.SetSubscriptions(accountId);
        api.RevenueCat.SetSubscriptions(otherAccountId, CreateSubscription("sub1", 0, 30));
        await SendTransferAsync(api, accountId, otherAccountId);

        await RunAsync(api);

        Assert.Equal((false, true), (await IsActiveAsync(api, accountId), await IsActiveAsync(api, otherAccountId)));
    }

    [Fact]
    public async Task RunAsync_OneAccountOfATransferFails_RefreshesTheOtherAndTriesAgain()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.SetSubscriptions(otherAccountId, CreateSubscription("sub1", 0, 30));
        api.RevenueCat.Failure = request =>
            request.RequestUri!.ToString().Contains($"{accountId}", StringComparison.Ordinal) ? new HttpResponseMessage(HttpStatusCode.Locked) : null;
        await SendTransferAsync(api, accountId, otherAccountId);

        await RunAsync(api);

        Assert.True(await IsActiveAsync(api, otherAccountId));
        Assert.Single(await ReadEventsAsync(api), storedEvent => storedEvent is { Body: not null, NextAttemptAt: not null });
    }

    [Fact]
    public async Task RunAsync_RateLimitedForTheSecondAccountOfATransfer_EndsTheRunAndWaitsAsLongAsAsked()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.Failure = request =>
            request.RequestUri!.ToString().Contains($"{accountId}", StringComparison.Ordinal)
                ? new HttpResponseMessage(HttpStatusCode.Locked)
                : new HttpResponseMessage(HttpStatusCode.TooManyRequests)
                {
                    Headers = { RetryAfter = new RetryConditionHeaderValue(TimeSpan.FromHours(2)) },
                };
        await SendTransferAsync(api, accountId, otherAccountId);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        await SendEventAsync(api, CreateEvent("event2", "RENEWAL", ("app_user_id", $"{accountId}")));

        await RunAsync(api);

        Assert.Equal(2, api.RevenueCat.Requests.Count);
        Assert.Equal(api.TimeProvider.GetUtcNow().AddHours(2), (await ReadEventsAsync(api))[0].NextAttemptAt);
    }

    [Fact]
    public async Task RunAsync_UnexpectedExceptionForTheSecondAccountOfATransfer_LogsIt()
    {
        var logRecords = new List<LogRecord>();
        await using var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords);
        var accountId = await api.GetMeAsync(AuthUserId);
        var otherAccountId = await api.GetMeAsync(OtherAuthUserId);
        api.RevenueCat.SetSubscriptions(otherAccountId, CreateUnusableSubscription("sub1"));
        api.RevenueCat.Failure = request =>
            request.RequestUri!.ToString().Contains($"{accountId}", StringComparison.Ordinal) ? new HttpResponseMessage(HttpStatusCode.Locked) : null;
        await SendTransferAsync(api, accountId, otherAccountId);

        await RunAsync(api);

        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == "RevenueCatProcessingInterrupted");
        Assert.Single(await ReadEventsAsync(api), storedEvent => storedEvent is { Body: not null, NextAttemptAt: not null });
    }

    [Fact]
    public async Task RunAsync_EventNamesRefundButAccessGoesOn_ChangesNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await SendEventAsync(api, CreateEvent("event1", "CANCELLATION", ("cancel_reason", "CUSTOMER_SUPPORT"), ("app_user_id", $"{accountId}")));

        await RunAsync(api);

        Assert.True(await IsActiveAsync(api, accountId));
        Assert.Null(Assert.Single(await ReadSubscriptionsAsync(api)).RefundedPeriodStartsAt);
    }

    [Fact]
    public async Task RunAsync_RetentionOver_RemovesEventsInEveryState()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        await SendEventAsync(api, CreateEvent("event1", "RENEWAL"));
        await SendEventAsync(api, [1, 2, 3]);
        await RunAsync(api);
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.InternalServerError);
        await SendEventAsync(api, CreateEvent("event2", "RENEWAL", ("app_user_id", $"{accountId}")));
        api.TimeProvider.Advance(TimeSpan.FromDays(2));
        await RunAsync(api);
        Assert.Equal(3, (await ReadEventsAsync(api)).Count);

        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await RunAsync(api);

        Assert.Empty(await ReadEventsAsync(api));
    }

    [Fact]
    public async Task Service_EventReceived_ProcessesItInTheBackground()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["RevenueCat:BackgroundEnabled"] = "true" }
        );
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await SendEventAsync(api, CreateEvent("event1", "INITIAL_PURCHASE", ("app_user_id", $"{accountId}")));

        for (var attempt = 0; attempt < 200 && !await IsActiveAsync(api, accountId); attempt++)
        {
            api.TimeProvider.Advance(TimeSpan.FromSeconds(5));
            await Task.Delay(20, TestContext.Current.CancellationToken);
        }

        Assert.True(await IsActiveAsync(api, accountId));
    }

    // Its end is beyond the range of a date
    private static JsonObject CreateUnusableSubscription(string id)
    {
        var subscription = CreateSubscription(id, 0, 30);
        subscription["current_period_ends_at"] = long.MaxValue;
        return subscription;
    }

    private static Task<HttpStatusCode> SendTransferAsync(ApiHost api, Guid fromAccountId, Guid toAccountId) =>
        SendEventAsync(
            api,
            CreateEvent(
                "transfer",
                "TRANSFER",
                ("transferred_from", new JsonArray($"{fromAccountId}")),
                ("transferred_to", new JsonArray($"{toAccountId}"))
            )
        );
}
