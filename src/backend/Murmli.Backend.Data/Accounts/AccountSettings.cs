using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Data.Accounts;

public class AccountSettings : SyncRecord
{
    public string? Language { get; set; }

    public DateTimeOffset LanguageChangedAt { get; set; }

    public bool? SendErrorReports { get; set; }

    public DateTimeOffset SendErrorReportsChangedAt { get; set; }
}
