using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Npgsql;

namespace Murmli.Backend.Ai.Settings;

internal static class AiSettingsWriter
{
    // Saves everything the context tracks together with the entry of the log
    public static async Task<AiSettingsChangeStatus> StoreAsync<TChange>(
        MurmliDbContext context,
        TChange change,
        Guid changeId,
        TimeSpan lockTimeout,
        CancellationToken cancellationToken
    )
        where TChange : class
    {
        context.Add(change);
        // The overload for a TimeSpan turns less than half a second into 0, which means no limit
        context.Database.SetCommandTimeout((int)Math.Ceiling(lockTimeout.TotalSeconds));
        try
        {
            await context.SaveChangesAsync(cancellationToken);
            return AiSettingsChangeStatus.Stored;
        }
        // Another change came first, or this is the replay of a commit whose answer was lost: only then the own change exists
        catch (DbUpdateException exception)
            when (exception is DbUpdateConcurrencyException
                || exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation }
            )
        {
            context.ChangeTracker.Clear();
            return await context.FindAsync<TChange>([changeId], cancellationToken) is null
                ? AiSettingsChangeStatus.Conflict
                : AiSettingsChangeStatus.Stored;
        }
        // Only the account of the change is a foreign key here
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.ForeignKeyViolation })
        {
            context.ChangeTracker.Clear();
            return AiSettingsChangeStatus.AccountGone;
        }
    }
}
