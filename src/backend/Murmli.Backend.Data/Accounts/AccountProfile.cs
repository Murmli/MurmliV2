using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Data.Accounts;

public class AccountProfile : SyncRecord
{
    public string DisplayName { get; set; } = "";

    public bool DisplayNameConfirmed { get; set; }
}
