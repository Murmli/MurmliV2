using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Settings;

public static class BillingSettings
{
    public static BillingSetting<int> StartingCredits { get; } = new("StartingCredits", 0, 1_000_000);

    public static IReadOnlyDictionary<CreditActionKind, BillingSetting<int>> ActionPrices { get; } =
        new Dictionary<CreditActionKind, BillingSetting<int>>
        {
            [CreditActionKind.RefineShoppingListItem] = new("RefineShoppingListItemPrice", 1, 1_000_000),
        };

    public static BillingSetting<TimeSpan> RenewalTolerance { get; } = new("RenewalTolerance", TimeSpan.Zero, TimeSpan.FromDays(7));

    public static BillingSetting<TimeSpan> RevenueCatEventRetention { get; } =
        new("RevenueCatEventRetention", TimeSpan.FromDays(1), TimeSpan.FromDays(365));

    internal static IReadOnlyList<BillingSetting> All { get; } =
    [
        StartingCredits,
        .. ActionPrices.Values,
        RenewalTolerance,
        RevenueCatEventRetention,
    ];
}
