using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class TestPreferenceType : SyncDataType<TestPreference>
{
    public const string DataTypeName = "testPreference";

    protected override void Define(SyncDataTypeBuilder<TestPreference> type)
    {
        type.Named(DataTypeName, SyncScope.PersonalKind).SingletonInScope();
        type.Field("tags", preference => preference.Tags, preference => preference.TagsChangedAt, SyncFieldTypes.KeyList(["red", "green", "blue"]))
            .RequiredOnCreate();
        type.Field("muted", preference => preference.Muted, preference => preference.MutedChangedAt, SyncFieldTypes.NullableBoolean());
    }
}
