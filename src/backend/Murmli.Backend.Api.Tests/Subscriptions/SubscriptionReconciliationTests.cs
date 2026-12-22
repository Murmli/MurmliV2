using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure;
using static Murmli.Backend.Api.Tests.Infrastructure.RevenueCatSteps;

namespace Murmli.Backend.Api.Tests.Subscriptions;

// ApiHost sets the interval to one hour
public class SubscriptionReconciliationTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string OtherAuthUserId = "AuthUser0000000000000000000002";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task RunAsync_ChangesWithoutEvents_FindsThemOnOneInstanceDespiteAFailingAccount()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var second = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, revenueCat: api.RevenueCat);
        var accountIds = new List<Guid>();
        for (var index = 0; index < 5; index++)
        {
            accountIds.Add(await api.GetMeAsync($"AuthUser000000000000000000001{index}"));
            api.RevenueCat.SetSubscriptions(accountIds[index], CreateSubscription($"sub{index}", 0, 30));
            await RefreshAsync(api, $"AuthUser000000000000000000001{index}");
            api.RevenueCat.SetSubscriptions(accountIds[index], CreateExpiredSubscription($"sub{index}", 0, 30));
        }

        api.RevenueCat.ClearRequests();
        await RunAsync(api);
        Assert.Empty(api.RevenueCat.Requests);
        api.TimeProvider.Advance(TimeSpan.FromHours(1));
        api.RevenueCat.Failure = request =>
            request.RequestUri!.ToString().Contains($"{accountIds[0]}", StringComparison.Ordinal)
                ? new HttpResponseMessage(HttpStatusCode.InternalServerError)
                : null;

        await Task.WhenAll(Enumerable.Range(0, 6).Select(index => RunAsync(index % 2 == 0 ? api : second)));

        Assert.Equal(5, api.RevenueCat.Requests.Count);
        Assert.Equal(4, (await ReadSubscriptionsAsync(api)).Count(subscription => subscription.RefundedPeriodStartsAt is not null));
        api.RevenueCat.ClearRequests();
        api.RevenueCat.Failure = null;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await RunAsync(second);
        Assert.Single(api.RevenueCat.Requests);
    }

    [Fact]
    public async Task RunAsync_TurnTakenByAnotherInstance_AsksForNoFurtherAccount()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var second = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider, revenueCat: api.RevenueCat);
        foreach (var authUserId in new[] { AuthUserId, OtherAuthUserId })
        {
            var accountId = await api.GetMeAsync(authUserId);
            api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
            await RefreshAsync(api, authUserId);
        }

        api.TimeProvider.Advance(TimeSpan.FromHours(1));
        api.RevenueCat.ClearRequests();
        var (started, answer) = api.RevenueCat.HoldNextAnswer();
        var run = RunAsync(api);
        await started;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var (secondStarted, secondAnswer) = api.RevenueCat.HoldNextAnswer();
        var secondRun = RunAsync(second);
        await secondStarted;

        answer.SetResult();
        await run;

        Assert.Equal(2, api.RevenueCat.Requests.Count);
        secondAnswer.SetResult();
        await secondRun;
        Assert.Equal(3, api.RevenueCat.Requests.Count);
    }

    [Fact]
    public async Task RunAsync_RateLimited_EndsTheTurn()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.RevenueCat.SetSubscriptions(await api.GetMeAsync(AuthUserId), CreateSubscription("sub1", 0, 30));
        api.RevenueCat.SetSubscriptions(await api.GetMeAsync(OtherAuthUserId), CreateSubscription("sub2", 0, 30));
        await RefreshAsync(api, AuthUserId);
        await RefreshAsync(api, OtherAuthUserId);
        api.TimeProvider.Advance(TimeSpan.FromHours(1));
        api.RevenueCat.Failure = _ => new HttpResponseMessage(HttpStatusCode.TooManyRequests);
        api.RevenueCat.ClearRequests();

        await RunAsync(api);

        Assert.Single(api.RevenueCat.Requests);
    }

    // The App Store renews up to a day early, RevenueCat shows the new period only once it has started and reports nothing then
    [Fact]
    public async Task RunAsync_PeriodOver_AsksWithGrowingDistanceUntilTheNextPeriodShows()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["RevenueCat:ReconciliationInterval"] = "06:00:00" }
        );
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 1));
        api.TimeProvider.SetUtcNow(Start.AddDays(1).AddHours(-1));
        await RefreshAsync(api, AuthUserId);
        var minutesOfQueries = new List<int>();
        for (var minute = 0; minute <= 130; minute++)
        {
            api.TimeProvider.SetUtcNow(Start.AddDays(1).AddMinutes(minute));
            api.RevenueCat.ClearRequests();
            await RunAsync(api);
            if (api.RevenueCat.Requests.Count > 0)
            {
                minutesOfQueries.Add(minute);
            }
        }

        Assert.Equal([1, 2, 4, 8, 16, 32, 64, 128], minutesOfQueries);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 1, 2));
        api.TimeProvider.SetUtcNow(Start.AddDays(1).AddMinutes(256));
        await RunAsync(api);
        Assert.Equal(Start.AddDays(1), Assert.Single(await ReadSubscriptionsAsync(api)).PaidPeriodStartsAt);
        api.RevenueCat.ClearRequests();
        api.TimeProvider.Advance(TimeSpan.FromHours(5));
        await RunAsync(api);
        Assert.Empty(api.RevenueCat.Requests);
    }

    [Fact]
    public async Task RunAsync_SubscriptionNoLongerListed_AsksUntilItsPeriodIsOver()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId);
        await RefreshAsync(api, AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        api.TimeProvider.Advance(TimeSpan.FromHours(1));

        await RunAsync(api);

        Assert.True(await IsActiveAsync(api, accountId));
        api.RevenueCat.SetSubscriptions(accountId);
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(31));
        api.RevenueCat.ClearRequests();
        await RunAsync(api);
        Assert.Empty(api.RevenueCat.Requests);
    }

    [Fact]
    public async Task RunAsync_SubscriptionEnded_AsksNoMoreAfterOneDay()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(30));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(31));
        api.RevenueCat.ClearRequests();
        await RunAsync(api);
        Assert.Single(api.RevenueCat.Requests);
        api.TimeProvider.SetUtcNow(Start.AddDays(40));

        await RunAsync(api);

        Assert.Single(api.RevenueCat.Requests);
    }

    // RevenueCat may report the end of the refunded period or the moment of the refund
    [Theory]
    [InlineData(30)]
    [InlineData(10)]
    public async Task RunAsync_RenewedAfterARefundWithoutAnEvent_FindsThePaidPeriod(double reportedEndDay)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var accountId = await api.GetMeAsync(AuthUserId);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 0, 30));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(10));
        api.RevenueCat.SetSubscriptions(accountId, CreateExpiredSubscription("sub1", 0, reportedEndDay));
        await RefreshAsync(api, AuthUserId);
        api.TimeProvider.SetUtcNow(Start.AddDays(29.5));
        await RunAsync(api);
        api.RevenueCat.SetSubscriptions(accountId, CreateSubscription("sub1", 30, 60));
        api.TimeProvider.SetUtcNow(Start.AddDays(30).AddHours(1));

        await RunAsync(api);

        Assert.True(await IsActiveAsync(api, accountId));
        var stored = Assert.Single(await ReadSubscriptionsAsync(api));
        Assert.Equal((Start.AddDays(30), Start), (stored.PaidPeriodStartsAt, stored.RefundedPeriodStartsAt));
    }
}
