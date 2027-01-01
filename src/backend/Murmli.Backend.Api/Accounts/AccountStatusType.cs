using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.Accounts;

internal sealed class AccountStatusType : SyncDataType<AccountStatus>
{
    public const string DataTypeName = "accountStatus";

    public const string MayWriteField = "mayWrite";

    public const string MayShareField = "mayShare";

    public const string MayTakeOverOwnershipField = "mayTakeOverOwnership";

    public const string ReasonField = "reason";

    public const string RefundLockedField = "refundLocked";

    public const string AiLockedField = "aiLocked";

    public const string LockedField = "locked";

    public const string AiPausedField = "aiPaused";

    private const int MaximumReasonLength = 50;

    protected override void Define(SyncDataTypeBuilder<AccountStatus> type)
    {
        type.Named(DataTypeName, SyncScope.PersonalKind).SingletonInScope().WrittenOnlyByServer();
        type.ServerField(MayWriteField, status => status.MayWrite, SyncFieldTypes.Boolean());
        type.ServerField(MayShareField, status => status.MayShare, SyncFieldTypes.Boolean());
        type.ServerField(MayTakeOverOwnershipField, status => status.MayTakeOverOwnership, SyncFieldTypes.Boolean());
        type.ServerField(ReasonField, status => status.Reason, SyncFieldTypes.Text(0, MaximumReasonLength));
        type.ServerField(RefundLockedField, status => status.IsRefundLocked, SyncFieldTypes.Boolean());
        type.ServerField(AiLockedField, status => status.IsAiLocked, SyncFieldTypes.Boolean());
        type.ServerField(LockedField, status => status.IsLocked, SyncFieldTypes.Boolean());
        type.ServerField(AiPausedField, status => status.IsAiPaused, SyncFieldTypes.Boolean());
    }
}
