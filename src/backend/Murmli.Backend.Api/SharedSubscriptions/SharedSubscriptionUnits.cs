using System.Data;
using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Api.SharedSubscriptions;

internal sealed class SharedSubscriptionUnits(MurmliDbContext context, IOptions<SyncOptions> options)
{
    private readonly string lockTimeout = string.Create(CultureInfo.InvariantCulture, $"{(long)options.Value.LockTimeout.TotalMilliseconds}ms");

    public Task<TResult> ExecuteAsync<TResult>(
        Func<CancellationToken, Task<TResult>> executeAttemptAsync,
        Func<CancellationToken, Task<bool>> verifyAsync,
        CancellationToken cancellationToken = default
    ) =>
        context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                async attemptCancellationToken =>
                {
                    context.ChangeTracker.Clear();
                    context.Database.AutoSavepointsEnabled = false;
                    await context.Database.ExecuteSqlAsync($"SELECT set_config('lock_timeout', {lockTimeout}, true)", attemptCancellationToken);
                    return await executeAttemptAsync(attemptCancellationToken);
                },
                verifyAsync,
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
}
