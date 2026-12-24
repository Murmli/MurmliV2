namespace Murmli.Backend.Billing.RevenueCat;

internal sealed record RevenueCatSubscription(
    string Id,
    string Environment,
    string Status,
    bool GivesAccess,
    bool PendingPayment,
    long CurrentPeriodStartsAt,
    long? CurrentPeriodEndsAt,
    string? ProductId = null,
    string? AutoRenewalStatus = null,
    string? ManagementUrl = null
);
