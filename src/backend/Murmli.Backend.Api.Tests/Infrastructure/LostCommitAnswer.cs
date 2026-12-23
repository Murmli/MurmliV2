using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class LostCommitAnswer : DbTransactionInterceptor
{
    public int CommitsUntilLoss { get; set; }

    public bool ReachesDatabase { get; init; } = true;

    public override ValueTask<InterceptionResult> TransactionCommittingAsync(
        DbTransaction transaction,
        TransactionEventData eventData,
        InterceptionResult result,
        CancellationToken cancellationToken = default
    )
    {
        if (!ReachesDatabase)
        {
            CountCommit();
        }

        return ValueTask.FromResult(result);
    }

    public override Task TransactionCommittedAsync(
        DbTransaction transaction,
        TransactionEndEventData eventData,
        CancellationToken cancellationToken = default
    )
    {
        if (ReachesDatabase)
        {
            CountCommit();
        }

        return Task.CompletedTask;
    }

    private void CountCommit()
    {
        if (CommitsUntilLoss > 0 && --CommitsUntilLoss == 0)
        {
            throw new NpgsqlException("The connection was lost on purpose.", new IOException());
        }
    }
}
