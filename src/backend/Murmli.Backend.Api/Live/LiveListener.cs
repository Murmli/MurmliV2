using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Diagnostics;
using Murmli.Backend.Data;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Live;
using Npgsql;
using OpenTelemetry;

namespace Murmli.Backend.Api.Live;

internal sealed partial class LiveListener(
    IServiceScopeFactory scopeFactory,
    LiveConnectionRegistry registry,
    ApiTelemetry telemetry,
    IOptions<SyncOptions> options,
    ILogger<LiveListener> logger
) : BackgroundService
{
    private const string ApplicationName = "murmli-live-listener";

    private static readonly TimeSpan FirstRetryDelay = TimeSpan.FromSeconds(1);

    private static readonly TimeSpan MaximumRetryDelay = TimeSpan.FromSeconds(30);

    private readonly Guid instanceId = Guid.NewGuid();

    private readonly SyncLiveOptions liveOptions = options.Value.Live;

    private readonly Lock probeGate = new();

    private Guid? pendingProbeId;

    private bool probeReceived;

    // Only stoppingToken ends the listener: an escaping exception would stop the whole host
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var retryDelay = TimeSpan.Zero;
        long? lostTimestamp = null;
        while (true)
        {
            Exception? lossException = null;
            try
            {
                await using var connection = await OpenAsync(stoppingToken);
                var outageDuration = lostTimestamp is { } lost ? Stopwatch.GetElapsedTime(lost) : (TimeSpan?)null;
                telemetry.RecordLiveListenerConnected(outageDuration);
                if (outageDuration is { } duration)
                {
                    LogReconnected((long)duration.TotalMilliseconds);
                }
                else
                {
                    LogStarted();
                }

                (lostTimestamp, retryDelay) = (null, TimeSpan.Zero);
                using var connected = CancellationTokenSource.CreateLinkedTokenSource(stoppingToken);
                var nudgingAll = NudgeAllAsync(connected.Token);
                try
                {
                    await CheckUntilMissedAsync(connection, stoppingToken);
                }
                finally
                {
                    await connected.CancelAsync();
                    await nudgingAll;
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                return;
            }
            catch (Exception exception)
            {
                lossException = exception;
            }

            lostTimestamp ??= Stopwatch.GetTimestamp();
            telemetry.RecordLiveListenerLost();
            LogConnectionLost(lossException);
            try
            {
                await Task.Delay(retryDelay, stoppingToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }

            retryDelay = retryDelay == TimeSpan.Zero ? FirstRetryDelay : TimeSpan.FromTicks(Math.Min(retryDelay.Ticks * 2, MaximumRetryDelay.Ticks));
        }
    }

    // Clones the connection of EF Core, so the listener signs in like every other access (in Azure with a fresh Entra token)
    private async Task<NpgsqlConnection> OpenAsync(CancellationToken cancellationToken)
    {
        NpgsqlConnection connection;
        await using (var scope = scopeFactory.CreateAsyncScope())
        {
            var entityFrameworkConnection = (NpgsqlConnection)scope.ServiceProvider.GetRequiredService<MurmliDbContext>().Database.GetDbConnection();
            var connectionString = new NpgsqlConnectionStringBuilder(entityFrameworkConnection.ConnectionString)
            {
                Pooling = false,
                ApplicationName = ApplicationName,
            }.ConnectionString;
            connection = await entityFrameworkConnection.CloneWithAsync(connectionString, cancellationToken);
        }

        try
        {
            using (SuppressInstrumentationScope.Begin())
            {
                await connection.OpenAsync(cancellationToken);
            }

            connection.Notification += (_, notification) => Handle(notification.Payload);
            using (SuppressInstrumentationScope.Begin())
            {
                await SyncLiveNotifications.ListenAsync(connection, cancellationToken);
            }

            return connection;
        }
        catch
        {
            await connection.DisposeAsync();
            throw;
        }
    }

    // The probe proves the connection, the LISTEN registration and the delivery at once
    private async Task CheckUntilMissedAsync(NpgsqlConnection connection, CancellationToken cancellationToken)
    {
        var sinceLastCheck = Stopwatch.StartNew();
        while (true)
        {
            var untilCheck = liveOptions.SelfCheckInterval - sinceLastCheck.Elapsed;
            if (untilCheck > TimeSpan.Zero)
            {
                await WaitAsync(connection, untilCheck, cancellationToken);
                continue;
            }

            if (!await ProbeAsync(connection, cancellationToken))
            {
                telemetry.RecordLiveListenerSelfCheck(LiveListenerSelfCheckResult.Missed);
                LogSelfCheckMissed();
                return;
            }

            telemetry.RecordLiveListenerSelfCheck(LiveListenerSelfCheckResult.Succeeded);
            sinceLastCheck.Restart();
        }
    }

    // On a connection that only seems open, the send alone would wait for the command timeout
    private async Task<bool> ProbeAsync(NpgsqlConnection connection, CancellationToken cancellationToken)
    {
        var probeId = Guid.NewGuid();
        lock (probeGate)
        {
            (pendingProbeId, probeReceived) = (probeId, false);
        }

        var sinceProbe = Stopwatch.StartNew();
        using (var sendTimeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken))
        {
            sendTimeout.CancelAfter(liveOptions.SelfCheckTimeout);
            try
            {
                using (SuppressInstrumentationScope.Begin())
                {
                    await SyncLiveNotifications.SendProbeAsync(connection, instanceId, probeId, sendTimeout.Token);
                }
            }
            catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
            {
                return false;
            }
        }

        while (!IsProbeReceived() && sinceProbe.Elapsed < liveOptions.SelfCheckTimeout)
        {
            await WaitAsync(connection, liveOptions.SelfCheckTimeout - sinceProbe.Elapsed, cancellationToken);
        }

        return IsProbeReceived();
    }

    // Npgsql reads a timeout of 0 milliseconds as infinite
    private static Task WaitAsync(NpgsqlConnection connection, TimeSpan timeout, CancellationToken cancellationToken) =>
        connection.WaitAsync(TimeSpan.FromMilliseconds(Math.Max(1, Math.Ceiling(timeout.TotalMilliseconds))), cancellationToken);

    private bool IsProbeReceived()
    {
        lock (probeGate)
        {
            return probeReceived;
        }
    }

    // Runs on the reading flow of Npgsql: fast, and never throws
    private void Handle(string payload)
    {
        if (!SyncLiveNotifications.TryParse(payload, out var message))
        {
            return;
        }

        switch (message)
        {
            case SyncLiveNudge nudge:
                foreach (var accountId in nudge.AccountIds)
                {
                    registry.Nudge(accountId, accountId == nudge.OriginAccountId ? nudge.OriginDeviceId : null);
                }

                break;
            case SyncLiveAccountGone gone:
                registry.EndAccount(gone.AccountId, LiveConnectionEnd.AccountDeleted);
                break;
            case SyncLiveProbe probe when probe.InstanceId == instanceId:
                lock (probeGate)
                {
                    probeReceived |= probe.ProbeId == pendingProbeId;
                }

                break;
        }
    }

    // Notifications sent while nobody listened are lost, so every connection gets one nudge, spread over the window devices also use
    private async Task NudgeAllAsync(CancellationToken cancellationToken)
    {
        var connections = registry.Snapshot();
        Random.Shared.Shuffle(connections);
        var window = TimeSpan.FromSeconds(liveOptions.UnannouncedReconnectWindowSeconds);
        var start = Stopwatch.GetTimestamp();
        try
        {
            for (var index = 0; index < connections.Length; index++)
            {
                var untilNudge = window * index / connections.Length - Stopwatch.GetElapsedTime(start);
                if (untilNudge > TimeSpan.Zero)
                {
                    await Task.Delay(untilNudge, cancellationToken);
                }

                connections[index].Nudge();
            }
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { }
    }
}
