using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Accounts;

internal sealed class AccountSettingsType : SyncDataType<AccountSettings>
{
    public const string DataTypeName = "accountSettings";

    protected override void Define(SyncDataTypeBuilder<AccountSettings> type)
    {
        type.Named(DataTypeName, SyncScope.PersonalKind).SingletonInScope();
        type.Field("language", settings => settings.Language, settings => settings.LanguageChangedAt, SyncFieldTypes.NullableKey(AccountSettingsCatalog.Languages));
        type.Field(
            "sendErrorReports",
            settings => settings.SendErrorReports,
            settings => settings.SendErrorReportsChangedAt,
            SyncFieldTypes.NullableBoolean()
        );
    }
}
