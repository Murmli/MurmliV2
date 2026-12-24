using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.SyncSimulation;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Sync;

public class SyncAccountAccessConvergenceTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly string[] DataTypes = [.. SyncTestDevice.AllDataTypes, SyncTestDevice.AccountStatusDataType];

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    [InlineData(4)]
    [InlineData(5)]
    public async Task PermissionTakenAwayAtRandom_AllDevicesConverge(int seed)
    {
        await using var environment = await SyncSimulationEnvironment.StartAsync(postgres.CreateDatabaseConnectionString());
        var random = new Random(seed);
        var owner = await SyncTestDevice.SignInAsync(environment.Apis[0]);
        var member = await SyncTestDevice.SignInAsync(environment.Apis[1]);
        var boardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(boardId, environment.Apis[0].TimeProvider.GetUtcNow(), "board"));
        await SharingSteps.AddMemberAsync(environment.Apis[0], owner, member, boardId);
        var accounts = new[] { new SimulatedAccount(owner), new SimulatedAccount(member) };
        var devices = accounts
            .SelectMany(account =>
                environment.Apis.Select(api => new SimulatedDevice(account, account.Device.OtherDevice(api), boardId, new Random(random.Next())))
            )
            .ToList();

        await Task.WhenAll([
            .. devices.Select(device => device.RunAsync(environment.Apis[0].TimeProvider, 80)),
            .. accounts.Select(account => ChangeAccessAsync(environment, account, new Random(random.Next()), 40)),
        ]);
        foreach (var device in devices)
        {
            await device.SyncAsync([]);
        }

        foreach (var account in accounts)
        {
            var fresh = new SimulatedDevice(account, account.Device.OtherDevice(environment.Apis[0]), boardId, random);
            await fresh.SyncAsync([]);
            Assert.Equal(account.MayWrite, fresh.MayWrite);
            foreach (var device in devices.Where(device => device.Account == account))
            {
                Assert.Equal(fresh.Records, device.Records);
            }
        }

        Assert.True(devices.Sum(device => device.CheckedResultCount) > 0, "No result came back while the permission of its account stood still.");
        var results = devices.SelectMany(device => device.Results).ToList();
        Assert.Contains(("applied", null), results);
        Assert.Contains(("rejected", "accountMayNotWrite"), results);
    }

    private static async Task ChangeAccessAsync(SyncSimulationEnvironment environment, SimulatedAccount account, Random random, int count)
    {
        for (var step = 0; step < count; step++)
        {
            var mayWrite = random.Next(2) == 0;
            account.BeginChange(mayWrite);
            using var response = await environment.Control.HttpClient.PostAsJsonAsync(
                "/account-access",
                new JsonObject
                {
                    ["subject"] = account.Device.AuthUserId,
                    ["mayWrite"] = mayWrite,
                    ["mayShare"] = random.Next(2) == 0,
                    ["mayTakeOverOwnership"] = random.Next(2) == 0,
                },
                TestContext.Current.CancellationToken
            );
            Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
            account.EndChange();
            await Task.Delay(random.Next(30), TestContext.Current.CancellationToken);
        }
    }

    private sealed class SimulatedAccount(SyncTestDevice device)
    {
        private int changes;

        public SyncTestDevice Device => device;

        public bool MayWrite { get; private set; } = true;

        // Even while no change is under way
        public int Changes => Volatile.Read(ref changes);

        public void BeginChange(bool mayWrite)
        {
            Interlocked.Increment(ref changes);
            MayWrite = mayWrite;
        }

        public void EndChange() => Interlocked.Increment(ref changes);
    }

    private sealed class SimulatedDevice(SimulatedAccount account, SyncTestDevice device, Guid boardId, Random random)
    {
        private readonly SortedDictionary<string, string> records = new(StringComparer.Ordinal);

        public SimulatedAccount Account => account;

        public IEnumerable<KeyValuePair<string, string>> Records => records;

        public List<(string Status, string? Reason)> Results { get; } = [];

        public int CheckedResultCount { get; private set; }

        public bool MayWrite =>
            JsonNode.Parse(records.Single(record => record.Key.Contains(SyncTestDevice.AccountStatusDataType)).Value)!["mayWrite"]!.GetValue<bool>();

        public async Task RunAsync(TimeProvider timeProvider, int count)
        {
            for (var step = 0; step < count; step++)
            {
                await SyncAsync([.. Enumerable.Range(0, random.Next(4)).Select(_ => CreateCommand(timeProvider.GetUtcNow()))]);
            }
        }

        public async Task SyncAsync(IReadOnlyList<JsonObject> commands)
        {
            var changesBefore = account.Changes;
            var mayWrite = account.MayWrite;
            var response = await device.SyncAsync(DataTypes, commands);
            if (changesBefore % 2 == 0 && account.Changes == changesBefore)
            {
                CheckedResultCount += response.Results.Count;
                Assert.All(response.Results, result => Assert.Equal(mayWrite, result.Reason != "accountMayNotWrite"));
            }

            Results.AddRange(response.Results.Select(result => (result.Status, result.Reason)));
            Assert.Empty(response.RemovedScopes);
            foreach (var block in response.Scopes)
            {
                var prefix = $"{block.ScopeId}/";
                if (block.FullState)
                {
                    foreach (var key in records.Keys.Where(key => key.StartsWith(prefix, StringComparison.Ordinal)).ToList())
                    {
                        records.Remove(key);
                    }
                }

                foreach (var record in block.Records)
                {
                    records[$"{prefix}{record.DataType}/{record.Id}"] = record.Fields.GetRawText();
                }

                foreach (var record in block.DeletedRecords)
                {
                    records.Remove($"{prefix}{record.DataType}/{record.Id}");
                }
            }
        }

        private JsonObject CreateCommand(DateTimeOffset now)
        {
            var title = random.Next(1000).ToString();
            var known = records.Keys.Where(key => key.Contains(random.Next(2) == 0 ? "/testNote/" : "/testCard/")).ToList();
            if (known.Count == 0 || random.Next(3) == 0)
            {
                return random.Next(2) == 0
                    ? device.CreateNote(Guid.NewGuid(), now, title)
                    : device.CreateCard(boardId, Guid.NewGuid(), now, title);
            }

            var key = known[random.Next(known.Count)];
            var recordId = Guid.Parse(key[(key.LastIndexOf('/') + 1)..]);
            return (key.Contains("/testNote/"), random.Next(3) == 0) switch
            {
                (true, true) => device.DeleteNote(recordId, now),
                (true, false) => device.SetNoteFields(recordId, now, SyncTestCommands.TitleFields(title)),
                (false, true) => device.DeleteCard(boardId, recordId, now),
                (false, false) => device.SetCardFields(boardId, recordId, now, new JsonObject { ["text"] = title }),
            };
        }
    }
}
