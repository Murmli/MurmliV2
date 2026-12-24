namespace Murmli.Backend.Billing.RevenueCat;

internal sealed record RevenueCatPage<TItem>(IReadOnlyList<TItem> Items, string? NextPage = null);
