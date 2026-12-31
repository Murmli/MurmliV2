using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class ControlledAccountAccessSource(MurmliDbContext context, AccountAccessControl control) : ISyncAccountAccessSource
{
    public async Task<SyncAccountAccess> ReadAsync(Guid accountId, CancellationToken cancellationToken = default)
    {
        var access = control.Get(accountId);
        var personalScope = await context
            .Set<SyncScope>()
            .Where(scope => scope.OwnerAccountId == accountId && scope.Kind == SyncScope.PersonalKind)
            .LeftJoin(context.Set<AccountStatus>(), scope => scope.Id, status => status.Id, (scope, status) => new { scope.Id, Status = status })
            .AsNoTracking()
            .SingleOrDefaultAsync(cancellationToken);
        var stored = personalScope?.Status is { } status
            ? new TestAccountAccess(status.MayWrite, status.MayShare, status.MayTakeOverOwnership, status.Reason)
            : null;
        return new SyncAccountAccess(
            access.MayWrite,
            access.MayShare,
            access.MayTakeOverOwnership,
            IsLocked: false,
            personalScope is null || stored == access
                ? null
                : new SyncServerCommand(
                    Guid.NewGuid(),
                    SyncActor.OnBehalfOf(accountId),
                    SyncCommandKind.Create,
                    personalScope.Id,
                    SyncTestDevice.AccountStatusDataType,
                    personalScope.Id,
                    SyncServerFields.Of(
                        ("mayWrite", access.MayWrite),
                        ("mayShare", access.MayShare),
                        ("mayTakeOverOwnership", access.MayTakeOverOwnership),
                        ("reason", access.Reason)
                    )
                )
        );
    }
}
