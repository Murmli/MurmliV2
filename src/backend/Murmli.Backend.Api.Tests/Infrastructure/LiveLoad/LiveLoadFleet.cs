using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.Net;
using Murmli.Backend.Api.Tests.Infrastructure.SyncLoad;

namespace Murmli.Backend.Api.Tests.Infrastructure.LiveLoad;

internal sealed class LiveLoadFleet : IAsyncDisposable
{
    public const string ConnectOperation = "connect";

    public const string SyncOperation = "sync";

    public const int SetupParallelism = 50;

    private const int MaximumDevicesPerAccount = 3;

    private static readonly TimeSpan ConnectTimeout = TimeSpan.FromMinutes(5);

    private static readonly TimeSpan PollInterval = TimeSpan.FromMilliseconds(50);

    private static readonly string[] ReportedFailures =
    [
        $"{ConnectOperation}429",
        $"{ConnectOperation}503",
        $"{ConnectOperation}Unreachable",
        $"{SyncOperation}429",
        $"{SyncOperation}503",
        $"{SyncOperation}Unreachable",
    ];

    private readonly CancellationTokenSource stopping = new();

    private readonly ConcurrentDictionary<string, int> failures = new();

    private readonly ConcurrentQueue<string> unexpectedStatuses = new();

    private LiveLoadFleet(IReadOnlyList<SyncLoadDevice> signedInDevices, IReadOnlyList<int> devicesPerAccount, int seed)
    {
        // Consecutive seeds would give evenly spaced draws across clients with the seeded legacy generator
        var clientSeeds = new Random(seed);
        Accounts =
        [
            .. signedInDevices.Select(
                (device, accountIndex) =>
                    (IReadOnlyList<LiveLoadClient>)
                    [
                        .. Enumerable
                            .Range(0, devicesPerAccount[accountIndex])
                            .Select(deviceIndex => new LiveLoadClient(
                                deviceIndex == 0 ? device : device.OtherDevice(),
                                this,
                                new Random(clientSeeds.Next())
                            )),
                    ]
            ),
        ];
        Clients = [.. Accounts.SelectMany(account => account)];
    }

    public IReadOnlyList<IReadOnlyList<LiveLoadClient>> Accounts { get; }

    public IReadOnlyList<LiveLoadClient> Clients { get; }

    public static IReadOnlyList<int> PlanDevicesPerAccount(int connections, int seed)
    {
        var random = new Random(seed);
        var plan = new List<int>();
        for (var remaining = connections; remaining > 0; remaining -= plan[^1])
        {
            plan.Add(Math.Min(random.Next(1, MaximumDevicesPerAccount + 1), remaining));
        }

        return plan;
    }

    public static async Task<LiveLoadFleet> CreateAsync(HttpClient httpClient, IReadOnlyList<int> devicesPerAccount, int seed)
    {
        var signedInDevices = new SyncLoadDevice[devicesPerAccount.Count];
        await Parallel.ForEachAsync(
            Enumerable.Range(0, devicesPerAccount.Count),
            new ParallelOptions { MaxDegreeOfParallelism = SetupParallelism, CancellationToken = TestContext.Current.CancellationToken },
            async (accountIndex, _) => signedInDevices[accountIndex] = await SyncLoadDevice.SignInAsync(httpClient)
        );
        return new LiveLoadFleet(signedInDevices, devicesPerAccount, seed);
    }

    public Task ConnectAsync() =>
        Parallel.ForEachAsync(
            Clients,
            new ParallelOptions { MaxDegreeOfParallelism = SetupParallelism, CancellationToken = TestContext.Current.CancellationToken },
            async (client, _) =>
            {
                client.Start(stopping.Token);
                var missing = await WaitAndCountMissingAsync([client], started => started.FirstSyncedConnectionAfter(0) is not null, ConnectTimeout);
                Assert.True(missing == 0, $"A live connection got no connected event and sync within {ConnectTimeout.TotalSeconds} seconds.");
            }
        );

    public void AssertNoUnexpectedStatus() => Assert.True(unexpectedStatuses.IsEmpty, $"Unexpected statuses: {string.Join(", ", unexpectedStatuses)}");

    public async Task<int> WaitAndCountMissingAsync(
        IReadOnlyCollection<LiveLoadClient> clients,
        Func<LiveLoadClient, bool> condition,
        TimeSpan timeout,
        TimeSpan stallTimeout = default
    )
    {
        var started = Stopwatch.GetTimestamp();
        var lastProgress = started;
        var lastMissing = clients.Count;
        while (true)
        {
            var missing = clients.Count(client => !condition(client));
            AssertNoUnexpectedStatus();
            foreach (var client in clients)
            {
                if (client.Running is { IsFaulted: true } faulted)
                {
                    await faulted;
                }
            }

            if (missing < lastMissing)
            {
                (lastMissing, lastProgress) = (missing, Stopwatch.GetTimestamp());
            }

            if (missing == 0 || (Stopwatch.GetElapsedTime(started) >= timeout && Stopwatch.GetElapsedTime(lastProgress) >= stallTimeout))
            {
                return missing;
            }

            await Task.Delay(PollInterval, TestContext.Current.CancellationToken);
        }
    }

    public IReadOnlyDictionary<string, int> ReadFailures() => new Dictionary<string, int>(failures);

    public IEnumerable<(string Name, double Value)> ReportFailuresSince(IReadOnlyDictionary<string, int> before) =>
        ReportedFailures.Select(name => (name, (double)(failures.GetValueOrDefault(name) - before.GetValueOrDefault(name))));

    public void CountFailure(string operation, HttpStatusCode? status) =>
        failures.AddOrUpdate(
            $"{operation}{(status is { } code ? ((int)code).ToString(CultureInfo.InvariantCulture) : "Unreachable")}",
            1,
            (_, count) => count + 1
        );

    public void RecordUnexpectedStatus(string operation, HttpStatusCode status) =>
        unexpectedStatuses.Enqueue($"{operation} {((int)status).ToString(CultureInfo.InvariantCulture)}");

    public async ValueTask DisposeAsync()
    {
        await stopping.CancelAsync();
        await Task.WhenAll(Clients.Select(client => client.Running ?? Task.CompletedTask));
        stopping.Dispose();
    }
}
