using System.Globalization;
using System.Net;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Cleanup;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Users;

public class StaleAccountDeletionContributorTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string CompletedEvent = "StaleAccountDeletionCompleted";

    private const string DeferredEvent = "StaleAccountDeletionDeferred";

    private const string AuthDeletionFailedEvent = "AuthUserDeletionFailed";

    private const string RunCompletedEvent = "SyncCleanupCompleted";

    [Fact]
    public async Task RunAsync_AuthDeletionFailsOnce_CompletesDeletionOnNextRun()
    {
        var logRecords = new List<LogRecord>();
        SyncTestDevice device;
        await using (var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), logRecords: logRecords, testDataTypes: true))
        {
            device = await SyncTestDevice.SignInAsync(api);
            await device.ApplyAllAsync(device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "note"));
            api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
            Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(device.AuthUserId));
            api.TimeProvider.Advance(TimeSpan.FromMinutes(11));

            await RunCleanupAsync(api);

            Assert.NotNull(Assert.Single(await ReadUsersAsync(api)).DeletionStartedAt);
            Assert.Equal(2, api.AuthService.Requests.Count);
            api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;

            await RunCleanupAsync(api);

            Assert.Empty(await ReadUsersAsync(api));
            Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, device.PersonalScopeId));
            Assert.Equal(3, api.AuthService.Requests.Count);
        }

        Assert.Equal(
            [AuthDeletionFailedEvent, AuthDeletionFailedEvent, RunCompletedEvent, CompletedEvent, RunCompletedEvent],
            logRecords
                .Select(logRecord => logRecord.EventId.Name)
                .Where(eventName => eventName is AuthDeletionFailedEvent or CompletedEvent or RunCompletedEvent)
        );
        var runFailure = logRecords.Where(logRecord => logRecord.EventId.Name == AuthDeletionFailedEvent).Skip(1).Single();
        Assert.Equal(device.AccountId, TestTelemetry.FindUserId(runFailure));
        var completed = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == CompletedEvent);
        Assert.Equal(LogLevel.Information, completed.LogLevel);
        Assert.Equal(device.AccountId, completed.Attributes!.ToDictionary()[TestTelemetry.UserIdProperty]);
    }

    [Fact]
    public async Task RunAsync_AppleRevocationFailed_CompletesDeletion()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        var logRecords = new List<LogRecord>();
        await using (var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString(), logRecords: logRecords))
        {
            await api.GetMeAsync(authUserId);
            api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
            Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(authUserId));
            api.AuthService.ResponseStatusCode = HttpStatusCode.OK;
            api.AuthService.ResponseBody = """{"appleRevocationFailed":true}""";
            api.TimeProvider.Advance(TimeSpan.FromMinutes(11));

            await RunCleanupAsync(api);

            Assert.Empty(await ReadUsersAsync(api));
        }

        Assert.Single(logRecords, logRecord => logRecord.EventId.Name == CompletedEvent);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(1000)]
    public async Task RunAsync_AuthDeletionFailsForFirstAccount_CompletesNextAccount(int batchSize)
    {
        const string failingAuthUserId = "AuthUser0000000000000000000001";
        const string completedAuthUserId = "AuthUser0000000000000000000002";
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Cleanup:BatchSize"] = batchSize.ToString(CultureInfo.InvariantCulture) }
        );
        await api.GetMeAsync(failingAuthUserId);
        await api.GetMeAsync(completedAuthUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(failingAuthUserId));
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(completedAuthUserId));
        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
        api.AuthService.FailingAuthUserId = failingAuthUserId;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(11));

        await RunCleanupAsync(api);

        Assert.Equal([failingAuthUserId], (await ReadUsersAsync(api)).Select(user => user.AuthUserId));
        Assert.Equal(4, api.AuthService.Requests.Count);
    }

    [Fact]
    public async Task RunAsync_ForeignScopeLocked_DefersAccountAndCompletesOthers()
    {
        const string completedAuthUserId = "AuthUser0000000000000000000001";
        var connectionString = postgres.CreateDatabaseConnectionString();
        var logRecords = new List<LogRecord>();
        SyncTestDevice deferredUser;
        Guid completedAccountId;
        await using (
            var api = await ApiHost.StartAsync(
                connectionString,
                new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
                logRecords: logRecords,
                testDataTypes: true
            )
        )
        {
            var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
            deferredUser = await SyncTestDevice.SignInAsync(api);
            var deferredUserEntryId = await SharingSteps.AddMemberAsync(api, owner, deferredUser, boardId);
            completedAccountId = await api.GetMeAsync(completedAuthUserId);
            await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(boardId))
            {
                Assert.Equal(HttpStatusCode.ServiceUnavailable, await api.DeleteMeAsync(deferredUser.AuthUserId));
                api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
                api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
                Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(completedAuthUserId));
                api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
                api.TimeProvider.Advance(TimeSpan.FromMinutes(11));

                await RunCleanupAsync(api);
            }

            var usersAfterLockedRun = await ReadUsersAsync(api);
            Assert.DoesNotContain(usersAfterLockedRun, user => user.Id == completedAccountId);
            Assert.NotNull(Assert.Single(usersAfterLockedRun, user => user.Id == deferredUser.AccountId).DeletionStartedAt);
            var deferredUserEntry = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == deferredUserEntryId);
            Assert.Equal((deferredUser.AccountId, SyncMemberState.Active), (deferredUserEntry.AccountId, deferredUserEntry.State));
            Assert.All(api.AuthService.Requests, request => Assert.DoesNotContain(deferredUser.AuthUserId, request.Body));

            await RunCleanupAsync(api);

            Assert.Equal([owner.AccountId], (await ReadUsersAsync(api)).Select(user => user.Id));
            Assert.DoesNotContain(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == deferredUserEntryId);
            Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
        }

        Assert.Equal(
            [DeferredEvent, CompletedEvent, RunCompletedEvent, CompletedEvent, RunCompletedEvent],
            logRecords
                .Select(logRecord => logRecord.EventId.Name)
                .Where(eventName => eventName is DeferredEvent or CompletedEvent or RunCompletedEvent)
        );
        var deferred = Assert.Single(logRecords, logRecord => logRecord.EventId.Name == DeferredEvent);
        Assert.Equal(LogLevel.Warning, deferred.LogLevel);
        Assert.Equal(deferredUser.AccountId, TestTelemetry.FindUserId(deferred));
        Assert.Equal(
            new object?[] { completedAccountId, deferredUser.AccountId },
            logRecords.Where(logRecord => logRecord.EventId.Name == CompletedEvent).Select(TestTelemetry.FindUserId)
        );
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == "SyncCleanupFailed");
    }

    [Fact]
    public async Task RunAsync_MarkedTenMinutesAgo_CompletesOnlyAfterwards()
    {
        await using var api = await ApiHost.StartAsync(postgres.CreateDatabaseConnectionString());
        const string authUserId = "AuthUser0000000000000000000001";
        await api.GetMeAsync(authUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(authUserId));
        api.TimeProvider.Advance(TimeSpan.FromMinutes(5));
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(authUserId));
        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(5));

        await RunCleanupAsync(api);

        Assert.Single(await ReadUsersAsync(api));
        Assert.Equal(2, api.AuthService.Requests.Count);
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        await RunCleanupAsync(api);

        Assert.Empty(await ReadUsersAsync(api));
        Assert.Equal(3, api.AuthService.Requests.Count);
    }

    [Fact]
    public async Task RunAsync_MoreStaleAccountsThanBatchSize_CompletesAllOldestMarkedFirst()
    {
        await using var api = await ApiHost.StartAsync(
            postgres.CreateDatabaseConnectionString(),
            new Dictionary<string, string?> { ["Sync:Cleanup:BatchSize"] = "1" }
        );
        await api.GetMeAsync("AuthUser0000000000000000000001");
        await api.GetMeAsync("AuthUser0000000000000000000002");
        // Marking the account with the larger id first keeps an order by id alone from passing
        var authUserIdsByDescendingId = await api.QueryDatabaseAsync(context =>
            context.Users.OrderByDescending(user => user.Id).Select(user => user.AuthUserId).ToArrayAsync(TestContext.Current.CancellationToken)
        );
        var olderAuthUserId = authUserIdsByDescendingId[0];
        var newerAuthUserId = authUserIdsByDescendingId[1];
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(olderAuthUserId));
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(newerAuthUserId));
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        // The first request of a new day rewrites the older account's row, so the physical row order differs from the marking order
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(olderAuthUserId));
        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;

        await RunCleanupAsync(api);

        Assert.Empty(await ReadUsersAsync(api));
        Assert.Collection(
            api.AuthService.Requests.Skip(3),
            first => Assert.Contains(olderAuthUserId, first.Body),
            second => Assert.Contains(newerAuthUserId, second.Body)
        );
    }

    private static Task RunCleanupAsync(ApiHost api) =>
        api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

    private static Task<User[]> ReadUsersAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Users.AsNoTracking().ToArrayAsync(TestContext.Current.CancellationToken));
}
