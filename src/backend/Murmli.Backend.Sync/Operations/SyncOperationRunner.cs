using System.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Options;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Configuration;
using Murmli.Backend.Sync.Extensions;
using Murmli.Backend.Sync.Membership;
using Murmli.Backend.Sync.Processing;
using Npgsql;

namespace Murmli.Backend.Sync.Operations;

public sealed class SyncOperationRunner(MurmliDbContext context, TimeProvider timeProvider, IOptions<SyncOptions> options)
{
    private readonly string lockTimeout = options.Value.GetLockTimeoutSetting();

    private string? AccountForeignKeyName =>
        context.Model.FindEntityType(typeof(ProcessedSyncCommand))!.GetForeignKeys().Single().GetConstraintName();

    // The callback may run more than once and returns the rejection; its changes commit together with the stored result
    public async Task<SyncOperationResult> RunAsync(
        SyncOperation operation,
        Func<CancellationToken, Task<string?>> applyAsync,
        CancellationToken cancellationToken = default
    )
    {
        var startedAt = timeProvider.GetUtcNowInMilliseconds();
        try
        {
            try
            {
                return await RunOnceAsync(operation, startedAt, applyAsync, cancellationToken);
            }
            catch (SyncClaimRaceException)
            {
                return await RunOnceAsync(operation, startedAt, applyAsync, cancellationToken);
            }
        }
        catch (PostgresException exception)
            when (exception.SqlState == PostgresErrorCodes.ForeignKeyViolation && exception.ConstraintName == AccountForeignKeyName)
        {
            return new SyncOperationResult(SyncMembershipRejection.AccountGone, IsRepetition: false);
        }
        catch (SyncAccountGoneException)
        {
            return new SyncOperationResult(SyncMembershipRejection.AccountGone, IsRepetition: false);
        }
    }

    // For work before the operation itself, which a repetition must not do again
    public async Task<SyncOperationResult?> FindResultAsync(
        Guid accountId,
        Guid operationId,
        string kind,
        CancellationToken cancellationToken = default
    ) =>
        await SyncClaims.ReadStoredOrDefaultAsync(context, accountId, operationId, cancellationToken) is not { } stored ? null
        : stored.Kind == kind ? new SyncOperationResult(stored.Reason, IsRepetition: true)
        : new SyncOperationResult(SyncMembershipRejection.OperationConflict, IsRepetition: false);

    private Task<SyncOperationResult> RunOnceAsync(
        SyncOperation operation,
        DateTimeOffset startedAt,
        Func<CancellationToken, Task<string?>> applyAsync,
        CancellationToken cancellationToken
    ) =>
        context
            .Database.CreateExecutionStrategy()
            .ExecuteInTransactionAsync(
                attemptCancellationToken => ClaimAndApplyAsync(operation, startedAt, applyAsync, attemptCancellationToken),
                // A replay after an ambiguous commit finds the claim and returns the stored result
                _ => Task.FromResult(false),
                IsolationLevel.ReadCommitted,
                cancellationToken
            );

    private async Task<SyncOperationResult> ClaimAndApplyAsync(
        SyncOperation operation,
        DateTimeOffset startedAt,
        Func<CancellationToken, Task<string?>> applyAsync,
        CancellationToken cancellationToken
    )
    {
        context.PrepareSyncUnitAttempt();
        var claim = new ProcessedSyncCommand
        {
            AccountId = operation.AccountId,
            CommandId = operation.OperationId,
            Kind = operation.Kind,
            ScopeId = operation.ScopeId,
            // No data type has an empty name, so the row never passes for a command on a record
            DataType = "",
            RecordId = operation.RecordId,
            ProcessedAt = startedAt,
            RetainFrom = startedAt,
        };
        if (!await SyncClaims.ClaimAsync(context, claim, lockTimeout, cancellationToken))
        {
            var stored = await SyncClaims.ReadStoredAsync(context, claim.AccountId, claim.CommandId, cancellationToken);
            return stored.Kind == claim.Kind && stored.ScopeId == claim.ScopeId && stored.RecordId == claim.RecordId
                ? new SyncOperationResult(stored.Reason, IsRepetition: true)
                : new SyncOperationResult(SyncMembershipRejection.OperationConflict, IsRepetition: false);
        }

        var rejection = await applyAsync(cancellationToken);
        SyncClaims.StoreResult(context, claim, rejection is null ? SyncResultStatus.Applied : SyncResultStatus.Rejected, rejection, cause: null);
        await context.SaveChangesAsync(cancellationToken);
        return new SyncOperationResult(rejection, IsRepetition: false);
    }
}
