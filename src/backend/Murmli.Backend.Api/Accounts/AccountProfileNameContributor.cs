using System.Text.Json;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Accounts;

internal sealed class AccountProfileNameContributor : ISyncAccountNameContributor
{
    public SyncServerCommand CreateCommand(SyncAccountName accountName) =>
        new(
            Guid.NewGuid(),
            SyncActor.OnBehalfOf(accountName.AccountId),
            SyncCommandKind.Create,
            accountName.PersonalScopeId,
            AccountProfileType.DataTypeName,
            accountName.PersonalScopeId,
            new Dictionary<string, JsonElement>
            {
                [AccountProfileType.DisplayNameField] = JsonSerializer.SerializeToElement(accountName.DisplayName),
                [AccountProfileType.DisplayNameConfirmedField] = JsonSerializer.SerializeToElement(accountName.IsConfirmed),
            }
        );
}
