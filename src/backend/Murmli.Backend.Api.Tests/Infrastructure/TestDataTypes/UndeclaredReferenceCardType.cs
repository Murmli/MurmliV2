using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class UndeclaredReferenceCardType : SyncDataType<TestCard>
{
    protected override void Define(SyncDataTypeBuilder<TestCard> type)
    {
        type.Named("undeclaredReferenceCard", TestBoardType.ScopeKindName).MaximumRecordsPerScope(1);
        type.Field("text", card => card.Text, card => card.TextChangedAt, SyncFieldTypes.Text(0, 100));
        type.ServerField("changedBy", card => card.ChangedByMemberId, SyncFieldTypes.MemberReference(), SyncServerFill.ActingMemberOnApply);
        type.ServerField(
            "createdBy",
            card => card.CreatedByMemberId,
            SyncFieldTypes.MemberReference(),
            SyncServerFill.ActingMemberOnCreate,
            isSentToDevices: false
        );
    }
}
