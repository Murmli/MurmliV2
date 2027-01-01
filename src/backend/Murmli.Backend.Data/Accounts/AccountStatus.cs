using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Data.Accounts;

public class AccountStatus : SyncRecord
{
    public bool MayWrite { get; set; }

    public bool MayShare { get; set; }

    public bool MayTakeOverOwnership { get; set; }

    public string Reason { get; set; } = "";

    public bool IsRefundLocked { get; set; }

    public bool IsAiLocked { get; set; }

    public bool IsLocked { get; set; }

    public bool IsAiPaused { get; set; }
}
