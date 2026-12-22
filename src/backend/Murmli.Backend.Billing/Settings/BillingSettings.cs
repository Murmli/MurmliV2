namespace Murmli.Backend.Billing.Settings;

public static class BillingSettings
{
    public static BillingSetting<int> StartingCredits { get; } = new("StartingCredits", 0, 1_000_000);

    internal static IReadOnlyList<BillingSetting> All { get; } = [StartingCredits];
}
