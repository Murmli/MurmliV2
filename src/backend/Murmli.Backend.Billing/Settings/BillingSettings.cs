using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.Settings;

public static class BillingSettings
{
    private const string SubscriptionQuotaPrefix = "SubscriptionQuota.";

    private const string SubscriptionShareablePrefix = "SubscriptionShareable.";

    public static BillingSetting<int> StartingCredits { get; } = new("StartingCredits", 0, 1_000_000);

    public static IReadOnlyDictionary<CreditActionKind, BillingSetting<int>> ActionPrices { get; } =
        new Dictionary<CreditActionKind, BillingSetting<int>>
        {
            [CreditActionKind.RefineShoppingListItem] = new("RefineShoppingListItemPrice", 1, 1_000_000),
        };

    public static BillingSetting<TimeSpan> RenewalTolerance { get; } = new("RenewalTolerance", TimeSpan.Zero, TimeSpan.FromDays(7));

    public static BillingSetting<TimeSpan> DepletionTolerance { get; } = new("DepletionTolerance", TimeSpan.Zero, TimeSpan.FromDays(7));

    public static BillingSetting<TimeSpan> RevenueCatEventRetention { get; } =
        new("RevenueCatEventRetention", TimeSpan.FromDays(1), TimeSpan.FromDays(365));

    public static BillingSetting<TimeSpan> RevenueCatDeletionRetention { get; } =
        new("RevenueCatDeletionRetention", TimeSpan.FromDays(1), TimeSpan.FromDays(3650));

    private static IReadOnlyList<BillingSetting> Required { get; } =
    [
        StartingCredits,
        .. ActionPrices.Values,
        RenewalTolerance,
        DepletionTolerance,
        RevenueCatEventRetention,
        RevenueCatDeletionRetention,
    ];

    // The product id is the one RevenueCat gives the product, different in each project and store
    public static BillingSetting<int> SubscriptionQuota(string? productId) => new(SubscriptionQuotaPrefix + productId, 1, 1_000_000);

    // No environment needs a setting per product, only the defaults say which products exist
    internal static IReadOnlyList<BillingSetting> GetAll(IEnumerable<string> defaultNames) =>
        [.. Required, .. defaultNames.Select(FindProductSetting).OfType<BillingSetting>()];

    private static BillingSetting? FindProductSetting(string name) =>
        name.StartsWith(SubscriptionQuotaPrefix, StringComparison.Ordinal) ? SubscriptionQuota(name[SubscriptionQuotaPrefix.Length..])
        : name.StartsWith(SubscriptionShareablePrefix, StringComparison.Ordinal) ? new BillingSetting<bool>(name, false, true)
        : null;
}
