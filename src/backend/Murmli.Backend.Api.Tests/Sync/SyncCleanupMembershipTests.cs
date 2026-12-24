using System.Net;
using System.Text.Json.Nodes;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Cleanup;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncCleanupMembershipTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string CompletedEvent = "SyncCleanupCompleted";

    private const string FailedEvent = "SyncCleanupFailed";

    private const string ReconciledMemberNameCount = "ReconciledMemberNameCount";

    private const string RemovedInvitationCount = "RemovedInvitationCount";

    private const string RemovedMemberEntryCount = "RemovedMemberEntryCount";

    private static readonly TimeSpan EndedInvitationRetention = TimeSpan.FromDays(1);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private readonly List<LogRecord> logRecords = [];

    [Fact]
    public async Task RunAsync_ActiveEntryNameDiffersFromAccount_ReconcilesAndBumpsVersion()
    {
        await using (var api = await StartApiAsync())
        {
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
        }

        Assert.Equal([1], ReadCompletedRunCounts(ReconciledMemberNameCount));
    }

    [Fact]
    public async Task RunAsync_EntryScopeLocked_SkipsEntryAndCompletesRun()
    {
        await using (var api = await StartApiAsync())
        {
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
        }

        Assert.Equal([1, 1], ReadCompletedRunCounts(ReconciledMemberNameCount));
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == FailedEvent);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(1000)]
    public async Task RunAsync_ExpiredInvitations_RemovedAfterRetention(int batchSize)
    {
        await using (var api = await StartApiAsync(batchSize))
        {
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
        }

        Assert.Equal([0, 2], ReadCompletedRunCounts(RemovedInvitationCount));
    }

    [Theory]
    [InlineData(1)]
    [InlineData(1000)]
    public async Task RunAsync_FormerEntries_RemovesUnreferencedKeepsReferenced(int batchSize)
    {
        await using (var api = await StartApiAsync(batchSize))
        {
            var owner = await SyncTestDevice.SignInAsync(api);
            var (firstBoardId, secondBoardId) = await CreateBoardsInRunOrderAsync(api, owner);
            // The first board keeps its only former entry, so with a batch size of 1 the run has to page on to the second board
            var (firstBoardMemberId, _) = await SharingSteps.AddFormerMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), firstBoardId);
            var (keptMemberId, keptCardId) = await SharingSteps.AddFormerMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), secondBoardId);
            var (removedMemberId, removedCardId) = await SharingSteps.AddFormerMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), secondBoardId);
            var now = api.TimeProvider.GetUtcNow();
            await owner.ApplyAllAsync(
                owner.SetCardFields(secondBoardId, keptCardId, now, new JsonObject { ["text"] = "changed" }),
                owner.DeleteCard(secondBoardId, removedCardId, now)
            );
            Assert.NotEqual(keptMemberId, (await SharedScopeQueries.ReadCardAsync(api, keptCardId))?.ChangedByMemberId);
            var firstBoardVersion = (await SharedScopeQueries.ReadScopeAsync(api, firstBoardId))?.Version;
            var secondBoardVersion = (await SharedScopeQueries.ReadScopeAsync(api, secondBoardId))?.Version;

            await RunCleanupAsync(api);

            Assert.Equal(
                SyncMemberState.Former,
                Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, firstBoardId), entry => entry.Id == firstBoardMemberId).State
            );
            var secondBoardEntries = await SharedScopeQueries.ReadMemberEntriesAsync(api, secondBoardId);
            Assert.Equal([keptMemberId], secondBoardEntries.Where(entry => entry.State == SyncMemberState.Former).Select(entry => entry.Id));
            Assert.DoesNotContain(secondBoardEntries, entry => entry.Id == removedMemberId);
            Assert.Equal(firstBoardVersion, (await SharedScopeQueries.ReadScopeAsync(api, firstBoardId))?.Version);
            Assert.Equal(secondBoardVersion + 1, (await SharedScopeQueries.ReadScopeAsync(api, secondBoardId))?.Version);
        }

        Assert.Equal([1], ReadCompletedRunCounts(RemovedMemberEntryCount));
    }

    [Fact]
    public async Task RunAsync_FormerEntryScopeLocked_SkipsScope()
    {
        await using (var api = await StartApiAsync())
        {
            var owner = await SyncTestDevice.SignInAsync(api);
            var (lockedBoardId, otherBoardId) = await CreateBoardsInRunOrderAsync(api, owner);
            foreach (var boardId in new[] { lockedBoardId, otherBoardId })
            {
                var (_, cardId) = await SharingSteps.AddFormerMemberAsync(api, owner, await SyncTestDevice.SignInAsync(api), boardId);
                await owner.ApplyAllAsync(owner.DeleteCard(boardId, cardId, api.TimeProvider.GetUtcNow()));
            }

            await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(lockedBoardId))
            {
                await RunCleanupAsync(api);
            }

            var lockedBoardEntryCountAfterLockedRun = (await SharedScopeQueries.ReadMemberEntriesAsync(api, lockedBoardId)).Count;
            var otherBoardEntryCountAfterLockedRun = (await SharedScopeQueries.ReadMemberEntriesAsync(api, otherBoardId)).Count;
            await RunCleanupAsync(api);

            Assert.Equal((2, 1), (lockedBoardEntryCountAfterLockedRun, otherBoardEntryCountAfterLockedRun));
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, lockedBoardId));
        }

        Assert.Equal([1, 1], ReadCompletedRunCounts(RemovedMemberEntryCount));
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == FailedEvent);
    }

    private static async Task<(Guid First, Guid Second)> CreateBoardsInRunOrderAsync(ApiHost api, SyncTestDevice owner)
    {
        // The run visits scopes in the order of their uuid, which Postgres compares like their text
        Guid[] boardIds = [.. new[] { Guid.NewGuid(), Guid.NewGuid() }.OrderBy(boardId => boardId.ToString(), StringComparer.Ordinal)];
        var now = api.TimeProvider.GetUtcNow();
        await owner.ApplyAllAsync([.. boardIds.Select(boardId => owner.CreateBoard(boardId, now, "board"))]);
        return (boardIds[0], boardIds[1]);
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
