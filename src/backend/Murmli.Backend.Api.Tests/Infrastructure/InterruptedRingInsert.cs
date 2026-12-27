using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class InterruptedRingInsert : DbCommandInterceptor
{
    public bool LosesNextAnswer { get; private set; } = true;

    // Data Protection stores its keys synchronously
    public override DbDataReader ReaderExecuted(DbCommand command, CommandExecutedEventData eventData, DbDataReader result)
    {
        if (LosesNextAnswer && command.CommandText.StartsWith("INSERT INTO data_protection.keys", StringComparison.Ordinal))
        {
            LosesNextAnswer = false;
            // The row is committed only once its reader is closed
            result.Close();
            throw new NpgsqlException("The connection was lost on purpose.", new IOException());
        }

        return result;
    }
}
