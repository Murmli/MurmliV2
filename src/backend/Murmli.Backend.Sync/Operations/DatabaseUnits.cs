using System.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Extensions;

namespace Murmli.Backend.Sync.Operations;

public sealed class DatabaseUnits(MurmliDbContext context, IOptions<SyncOptions> options)
{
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
                    await context.SetLockTimeoutAsync(options.Value.GetLockTimeoutSetting(), attemptCancellationToken);
                    return await executeAttemptAsync(attemptCancellationToken);
                },
                verifyAsync,
                IsolationLevel.ReadCommitted,
                cancellationToken
            );
}
