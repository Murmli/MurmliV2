using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class RootPreferenceType : SyncDataType<TestBoard>
{
    protected override void Define(SyncDataTypeBuilder<TestBoard> type)
    {
        type.Named("rootPreference", TestBoardType.ScopeKindName).ScopeRoot(1, 42).SingletonInScope();
        type.Field("title", board => board.Title, board => board.TitleChangedAt, SyncFieldTypes.Text(0, 100));
    }
}
