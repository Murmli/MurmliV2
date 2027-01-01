using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Billing.Access;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Accounts;

internal sealed class AccountAccessSource(MurmliDbContext context, AccountAccessReader accessReader) : ISyncAccountAccessSource
{
    public async Task<SyncAccountAccess> ReadAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var access = await accessReader.ReadAsync(accountId, cancellationToken);
        var personalScope = await context
            .Set<SyncScope>()
            .Where(scope => scope.OwnerAccountId == accountId && scope.Kind == SyncScope.PersonalKind)
            .LeftJoin(
                context.Set<AccountStatus>(),
                scope => scope.Id,
                status => status.Id,
                (scope, status) =>
                    new
                    {
                        scope.Id,
                        Status = status,
                        IsAiPaused = context.Set<AiPause>().Any(pause => pause.IsPaused),
                    }
            )
            .AsNoTracking()
            .SingleOrDefaultAsync(cancellationToken);
        return new SyncAccountAccess(
            access.MayWrite,
            access.MayShare,
            access.MayTakeOverOwnership,
            access.IsLocked,
            personalScope is null || IsUpToDate(personalScope.Status, access, personalScope.IsAiPaused)
                ? null
                : CreateStatusCommand(accountId, personalScope.Id, access, personalScope.IsAiPaused)
        );
    }

    private static bool IsUpToDate(AccountStatus? status, AccountAccess access, bool isAiPaused) =>
        status is not null
        && status.MayWrite == access.MayWrite
        && status.MayShare == access.MayShare
        && status.MayTakeOverOwnership == access.MayTakeOverOwnership
        && status.Reason == access.Reason
        && status.IsRefundLocked == access.IsRefundLocked
        && status.IsAiLocked == access.IsAiLocked
        && status.IsLocked == access.IsLocked
        && status.IsAiPaused == isAiPaused;

    private static SyncServerCommand CreateStatusCommand(Guid accountId, Guid personalScopeId, AccountAccess access, bool isAiPaused) =>
        new(
            Guid.NewGuid(),
            SyncActor.OnBehalfOf(accountId),
            SyncCommandKind.Create,
            personalScopeId,
            AccountStatusType.DataTypeName,
            personalScopeId,
            new Dictionary<string, JsonElement>
            {
                [AccountStatusType.MayWriteField] = JsonSerializer.SerializeToElement(access.MayWrite),
                [AccountStatusType.MayShareField] = JsonSerializer.SerializeToElement(access.MayShare),
                [AccountStatusType.MayTakeOverOwnershipField] = JsonSerializer.SerializeToElement(access.MayTakeOverOwnership),
                [AccountStatusType.ReasonField] = JsonSerializer.SerializeToElement(access.Reason),
                [AccountStatusType.RefundLockedField] = JsonSerializer.SerializeToElement(access.IsRefundLocked),
                [AccountStatusType.AiLockedField] = JsonSerializer.SerializeToElement(access.IsAiLocked),
                [AccountStatusType.LockedField] = JsonSerializer.SerializeToElement(access.IsLocked),
                [AccountStatusType.AiPausedField] = JsonSerializer.SerializeToElement(isAiPaused),
            }
        );
}
