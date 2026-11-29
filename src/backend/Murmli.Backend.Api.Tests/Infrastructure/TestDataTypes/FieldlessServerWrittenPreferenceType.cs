using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class FieldlessServerWrittenPreferenceType : SyncDataType<TestPreference>
{
    protected override void Define(SyncDataTypeBuilder<TestPreference> type)
    {
        type.Named("fieldlessServerWrittenPreference", SyncScope.PersonalKind).SingletonInScope().WrittenOnlyByServer();
    }
}
