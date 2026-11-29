using Murmli.Backend.Api.Users;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Accounts;

internal sealed class AccountProfileType : SyncDataType<AccountProfile>
{
    public const string DataTypeName = "accountProfile";

    public const string DisplayNameField = "displayName";

    public const string DisplayNameConfirmedField = "displayNameConfirmed";

    protected override void Define(SyncDataTypeBuilder<AccountProfile> type)
    {
        type.Named(DataTypeName, SyncScope.PersonalKind).SingletonInScope().WrittenOnlyByServer();
        type.ServerField(DisplayNameField, profile => profile.DisplayName, SyncFieldTypes.Text(0, DisplayNames.MaximumLength));
        type.ServerField(DisplayNameConfirmedField, profile => profile.DisplayNameConfirmed, SyncFieldTypes.Boolean());
    }
}
