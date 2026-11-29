using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class GroupedServerWrittenPreferenceType : SyncDataType<TestPreference>
{
    protected override void Define(SyncDataTypeBuilder<TestPreference> type)
    {
        type.Named("groupedServerWrittenPreference", SyncScope.PersonalKind).SingletonInScope().WrittenOnlyByServer();
        type.Field("muted", preference => preference.Muted, preference => preference.MutedChangedAt, SyncFieldTypes.NullableBoolean());
        type.ServerField("tags", preference => preference.Tags, SyncFieldTypes.KeyList(["red", "green", "blue"]));
    }
}
