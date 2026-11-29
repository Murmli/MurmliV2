using System.Net;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Sync.Cleanup;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncCleanupMembershipTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string CompletedEvent = "SyncCleanupCompleted";

    private const string FailedEvent = "SyncCleanupFailed";

    private const string ReconciledMemberNameCount = "ReconciledMemberNameCount";

    private const string RemovedInvitationCount = "RemovedInvitationCount";

    private static readonly TimeSpan EndedInvitationRetention = TimeSpan.FromDays(1);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private readonly List<LogRecord> logRecords = [];

    [Fact]
    public async Task RunAsync_ActiveEntryNameDiffersFromAccount_ReconcilesAndBumpsVersion()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        var listId = Assert.Single(await ShoppingListQueries.ReadOwnedListIdsAsync(api, device.AccountId));
        await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(listId))
        {
            await RenameWithFailedPropagationAsync(device, "Anna");
        }

        var staleList = await SharedScopeQueries.ReadScopeAsync(api, listId);
        Assert.NotNull(staleList);
        Assert.Equal(device.DisplayName, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, listId)).Name);

        await RunCleanupAsync(api);

        Assert.Equal("Anna", Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, listId)).Name);
        Assert.Equal(staleList.Version + 1, (await SharedScopeQueries.ReadScopeAsync(api, listId))?.Version);
        Assert.Equal([1], ReadCompletedRunCounts(ReconciledMemberNameCount));
    }

    [Fact]
    public async Task RunAsync_EntryScopeLocked_SkipsEntryAndCompletesRun()
    {
        await using var api = await StartApiAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        var listId = Assert.Single(await ShoppingListQueries.ReadOwnedListIdsAsync(api, device.AccountId));
        var boardId = Guid.NewGuid();
        await device.ApplyAllAsync(device.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board"));
        var administration = new DatabaseAdministration(connectionString);
        await using (await administration.LockScopeRowAsync(boardId))
        {
            await using (await administration.LockScopeRowAsync(listId))
            {
                await RenameWithFailedPropagationAsync(device, "Anna");
            }

            await RunCleanupAsync(api);
        }

        var boardEntryNameAfterLockedRun = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Name;
        var listEntryNameAfterLockedRun = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, listId)).Name;
        await RunCleanupAsync(api);

        Assert.Equal((device.DisplayName, "Anna"), (boardEntryNameAfterLockedRun, listEntryNameAfterLockedRun));
        Assert.Equal("Anna", Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Name);
        Assert.Equal([1, 1], ReadCompletedRunCounts(ReconciledMemberNameCount));
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == FailedEvent);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(1000)]
    public async Task RunAsync_ExpiredInvitations_RemovedAfterRetention(int batchSize)
    {
        await using var api = await StartApiAsync(batchSize);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var stranger = await SyncTestDevice.SignInAsync(api);
        var revoked = await owner.CreateValidInvitationAsync(boardId);
        using (var revocation = await owner.RevokeInvitationAsync(boardId, revoked.InvitationId))
        {
            Assert.Equal(HttpStatusCode.NoContent, revocation.StatusCode);
        }

        var expired = await owner.CreateValidInvitationAsync(boardId);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(30));
        var valid = await owner.CreateValidInvitationAsync(boardId);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(30) + EndedInvitationRetention);

        await RunCleanupAsync(api);

        Assert.Equal(3, (await SharedScopeQueries.ReadInvitationsAsync(api, boardId)).Count);
        using (var previewAtRetentionEnd = await stranger.PreviewInvitationAsync(expired.GetSecret()))
        {
            await SyncTestDevice.AssertProblemAsync(previewAtRetentionEnd, HttpStatusCode.Gone, TestProblemTypes.InvitationExpired);
        }

        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        await RunCleanupAsync(api);

        Assert.Equal(valid.InvitationId, Assert.Single(await SharedScopeQueries.ReadInvitationsAsync(api, boardId)).Id);
        using var previewAfterRetention = await stranger.PreviewInvitationAsync(expired.GetSecret());
        await SyncTestDevice.AssertProblemAsync(previewAfterRetention, HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        Assert.Equal([0, 2], ReadCompletedRunCounts(RemovedInvitationCount));
    }

    private static async Task RenameWithFailedPropagationAsync(SyncTestDevice device, string displayName)
    {
        using var response = await device.SetDisplayNameAsync(displayName);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
    }

    private static Task RunCleanupAsync(ApiHost api) =>
        api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

    private Task<ApiHost> StartApiAsync(int batchSize = 1000) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>
            {
                ["Sync:LockTimeout"] = "00:00:01",
                ["Database:MaxRetryDelay"] = "00:00:00.100",
                ["Sync:Cleanup:BatchSize"] = $"{batchSize}",
            },
            logRecords: logRecords,
            testDataTypes: true
        );

    private int[] ReadCompletedRunCounts(string property) =>
        [
            .. logRecords
                .Where(logRecord => logRecord.EventId.Name == CompletedEvent)
                .Select(logRecord => Assert.IsType<int>(logRecord.Attributes!.ToDictionary()[property])),
        ];
}
