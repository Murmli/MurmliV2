using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Sync.Processing;

internal static class SyncClaims
{
    public static async Task<bool> ClaimAsync(
        MurmliDbContext context,
        ProcessedSyncCommand processedCommand,
        string lockTimeout,
        CancellationToken cancellationToken = default
    ) =>
        await context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO sync.processed_commands (account_id, command_id, kind, scope_id, data_type, record_id, processed_at, retain_from)
            SELECT {processedCommand.AccountId}, {processedCommand.CommandId}, {processedCommand.Kind}, {processedCommand.ScopeId},
                {processedCommand.DataType}, {processedCommand.RecordId}, {processedCommand.ProcessedAt}, {processedCommand.RetainFrom}
            FROM (SELECT set_config('lock_timeout', {lockTimeout}, true)) AS settings
            ON CONFLICT (account_id, command_id) DO NOTHING
            """,
            cancellationToken
        ) == 1;

    public static async Task<bool> ClaimRejectedAsync(
        MurmliDbContext context,
        ProcessedSyncCommand processedCommand,
        string reason,
        string lockTimeout,
        CancellationToken cancellationToken = default
    ) =>
        await context.Database.ExecuteSqlAsync(
            $"""
            INSERT INTO sync.processed_commands (account_id, command_id, kind, scope_id, data_type, record_id, processed_at, retain_from, status, reason)
            SELECT {processedCommand.AccountId}, {processedCommand.CommandId}, {processedCommand.Kind}, {processedCommand.ScopeId},
                {processedCommand.DataType}, {processedCommand.RecordId}, {processedCommand.ProcessedAt}, {processedCommand.RetainFrom},
                {SyncResultStatus.Rejected.Key}, {reason}
            FROM (SELECT set_config('lock_timeout', {lockTimeout}, true)) AS settings
            ON CONFLICT (account_id, command_id) DO NOTHING
            """,
            cancellationToken
        ) == 1;

    // ON CONFLICT DO NOTHING locks no row, so the cleanup or an account deletion can remove it between a claim and this read
    public static async Task<SyncStoredClaim> ReadStoredAsync(
        MurmliDbContext context,
        Guid accountId,
        Guid commandId,
        CancellationToken cancellationToken = default
    ) => await ReadStoredOrDefaultAsync(context, accountId, commandId, cancellationToken) ?? throw new SyncClaimRaceException();

    public static async Task<SyncStoredClaim?> ReadStoredOrDefaultAsync(
        MurmliDbContext context,
        Guid accountId,
        Guid commandId,
        CancellationToken cancellationToken = default
    )
    {
        var stored = await context
            .Set<ProcessedSyncCommand>()
            .Where(command => command.AccountId == accountId && command.CommandId == commandId)
            .Select(command => new
            {
                command.Status,
                command.Reason,
                command.Cause,
                command.Kind,
                command.ScopeId,
                command.DataType,
                command.RecordId,
            })
            .SingleOrDefaultAsync(cancellationToken);
        if (stored is null)
        {
            return null;
        }

        return new SyncStoredClaim(
            stored.Status ?? throw new InvalidOperationException("A processed sync command has no stored result."),
            stored.Reason,
            stored.Cause,
            stored.Kind,
            stored.ScopeId,
            stored.DataType,
            stored.RecordId
        );
    }

    public static void StoreResult(
        MurmliDbContext context,
        ProcessedSyncCommand processedCommand,
        SyncResultStatus status,
        string? reason,
        string? cause
    )
    {
        var entry = context.Attach(processedCommand);
        processedCommand.Status = status;
        processedCommand.Reason = reason;
        processedCommand.Cause = cause;
        entry.Property(command => command.Status).IsModified = true;
        entry.Property(command => command.Reason).IsModified = true;
        entry.Property(command => command.Cause).IsModified = true;
    }
}
