using System.Diagnostics;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class LiveNotificationRecorder : IAsyncDisposable
{
    private const string Channel = "murmli_sync_live";

    private static readonly TimeSpan WaitTimeout = TimeSpan.FromSeconds(10);

    private static readonly TimeSpan PollInterval = TimeSpan.FromMilliseconds(20);

    private readonly string connectionString;

    private readonly NpgsqlConnection connection;

    private readonly CancellationTokenSource stopping = new();

    private readonly List<string> payloads = [];

    private Task listening = Task.CompletedTask;

    private LiveNotificationRecorder(string connectionString)
    {
        this.connectionString = new NpgsqlConnectionStringBuilder(connectionString) { Pooling = false }.ConnectionString;
        connection = new NpgsqlConnection(this.connectionString);
        connection.Notification += (_, notification) =>
        {
            if (LiveNotification.IsProbe(notification.Payload))
            {
                return;
            }

            lock (payloads)
            {
                payloads.Add(notification.Payload);
            }
        };
    }

    public static async Task<LiveNotificationRecorder> StartAsync(string connectionString)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var recorder = new LiveNotificationRecorder(connectionString);
        try
        {
            await recorder.connection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand($"LISTEN {Channel}", recorder.connection);
            await command.ExecuteNonQueryAsync(cancellationToken);
            recorder.listening = recorder.ListenAsync();
            return recorder;
        }
        catch
        {
            await recorder.DisposeAsync();
            throw;
        }
    }

    // Postgres delivers notifications in commit order, so once the marker sent now is here, every notification committed before it is too
    public async Task<IReadOnlyList<LiveNotification>> ReadCommittedAsync(Func<LiveNotification, bool> predicate)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var markerAccountId = Guid.NewGuid();
        await using (var markerConnection = new NpgsqlConnection(connectionString))
        {
            await markerConnection.OpenAsync(cancellationToken);
            await using var command = new NpgsqlCommand("SELECT pg_notify(@channel, @payload)", markerConnection);
            command.Parameters.AddWithValue("channel", Channel);
            command.Parameters.AddWithValue("payload", $"{LiveNotification.NudgeKind} - - {markerAccountId:N}");
            await command.ExecuteNonQueryAsync(cancellationToken);
        }

        bool IsMarker(LiveNotification notification) => notification.AccountIds.Contains(markerAccountId);

        var start = Stopwatch.GetTimestamp();
        while (true)
        {
            if (listening.IsFaulted)
            {
                await listening;
            }

            List<LiveNotification> notifications = [.. ReadPayloads().Select(LiveNotification.Parse)];
            if (notifications.Any(IsMarker))
            {
                return [.. notifications.TakeWhile(notification => !IsMarker(notification)).Where(predicate)];
            }

            Assert.True(
                Stopwatch.GetElapsedTime(start) < WaitTimeout,
                $"The marker live notification did not arrive within {WaitTimeout.TotalSeconds} seconds."
            );
            await Task.Delay(PollInterval, cancellationToken);
        }
    }

    public async ValueTask DisposeAsync()
    {
        await stopping.CancelAsync();
        try
        {
            await listening;
        }
        finally
        {
            await connection.DisposeAsync();
            stopping.Dispose();
        }
    }

    private string[] ReadPayloads()
    {
        lock (payloads)
        {
            return [.. payloads];
        }
    }

    private async Task ListenAsync()
    {
        try
        {
            while (true)
            {
                await connection.WaitAsync(stopping.Token);
            }
        }
        catch (OperationCanceledException) when (stopping.IsCancellationRequested) { }
    }
}
