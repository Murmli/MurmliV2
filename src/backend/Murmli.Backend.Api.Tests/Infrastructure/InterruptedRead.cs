using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class InterruptedRead(string table) : DbCommandInterceptor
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
            && command.CommandText.Contains(table, StringComparison.Ordinal)
            && --StatementsUntilInterruption == 0
        )
        {
            await Interruption();
        }

        return result;
    }
}
