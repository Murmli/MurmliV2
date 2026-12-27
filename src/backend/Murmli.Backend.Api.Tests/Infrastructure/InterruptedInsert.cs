using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class InterruptedInsert(string table) : DbCommandInterceptor
{
    public Func<Task> BeforeInsert { get; set; } = () => Task.CompletedTask;

    public bool LosesNextAnswer { get; set; }

    public override async ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(
        DbCommand command,
        CommandEventData eventData,
        InterceptionResult<DbDataReader> result,
        CancellationToken cancellationToken = default
    )
    {
        if (IsInsert(command))
        {
            await BeforeInsert();
        }

        return result;
    }

    public override async ValueTask<DbDataReader> ReaderExecutedAsync(
        DbCommand command,
        CommandExecutedEventData eventData,
        DbDataReader result,
        CancellationToken cancellationToken = default
    )
    {
        if (LosesNextAnswer && IsInsert(command))
        {
            LosesNextAnswer = false;
            // The row is committed only once its reader is closed
            await result.CloseAsync();
            throw new NpgsqlException("The connection was lost on purpose.", new IOException());
        }

        return result;
    }

    private bool IsInsert(DbCommand command) => command.CommandText.StartsWith($"INSERT INTO {table} (", StringComparison.Ordinal);
}
