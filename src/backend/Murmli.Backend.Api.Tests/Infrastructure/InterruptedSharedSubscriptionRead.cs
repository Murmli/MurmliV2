using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class InterruptedSharedSubscriptionRead : DbCommandInterceptor
{
    public int StatementsUntilInterruption { get; set; }

    public Func<Task> Interruption { get; set; } = () => Task.CompletedTask;

    public override async ValueTask<DbDataReader> ReaderExecutedAsync(
        DbCommand command,
        CommandExecutedEventData eventData,
        DbDataReader result,
        CancellationToken cancellationToken = default
    )
    {
        if (
            StatementsUntilInterruption > 0
            && command.CommandText.Contains("billing.shared_subscription", StringComparison.Ordinal)
            && --StatementsUntilInterruption == 0
        )
        {
            await Interruption();
        }

        return result;
    }
}
