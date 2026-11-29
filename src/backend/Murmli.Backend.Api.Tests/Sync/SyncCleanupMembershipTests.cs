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
        Assert.Equal([1], ReadReconciledMemberNameCounts());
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
        Assert.Equal([1, 1], ReadReconciledMemberNameCounts());
        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == FailedEvent);
    }

    private static async Task RenameWithFailedPropagationAsync(SyncTestDevice device, string displayName)
    {
        using var response = await device.SetDisplayNameAsync(displayName);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
    }

    private static Task RunCleanupAsync(ApiHost api) =>
        api.Services.GetRequiredService<SyncCleanupRunner>().RunAsync(TestContext.Current.CancellationToken);

    private Task<ApiHost> StartApiAsync() =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            logRecords: logRecords,
            testDataTypes: true
        );

    private int[] ReadReconciledMemberNameCounts() =>
        [
            .. logRecords
                .Where(logRecord => logRecord.EventId.Name == CompletedEvent)
                .Select(logRecord => Assert.IsType<int>(logRecord.Attributes!.ToDictionary()["ReconciledMemberNameCount"])),
        ];
}
