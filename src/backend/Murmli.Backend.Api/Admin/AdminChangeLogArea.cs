namespace Murmli.Backend.Api.Admin;

// Constants instead of a Smart Enum, the attributes of AdminChangeLogEntryResponse need them
internal static class AdminChangeLogArea
{
    public const string BillingSettings = "billingSettings";

    public const string AiPrices = "aiPrices";

    public const string AiModels = "aiModels";

    public const string AiKeys = "aiKeys";

    public const string AiPause = "aiPause";

    public const string AdminRole = "adminRole";

    public const string AiLock = "aiLock";

    public const string AccountLock = "accountLock";

    public const string CreditCorrections = "creditCorrections";

    public const string MinimumAppVersion = "minimumAppVersion";
}
