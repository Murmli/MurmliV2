namespace Murmli.Backend.Billing.Diagnostics;

internal static class LogEvents
{
    public const int BillingSettingInvalid = 4000;

    public const int BillingSettingWithoutDefault = 4001;

    public const int RevenueCatRequestFailed = 4002;

    public const int RevenueCatEventUnreadable = 4003;

    public const int RevenueCatProcessingInterrupted = 4004;

    public const int SubscriptionQuotaMissing = 4005;

    public const int QuotaGrantedToOtherAccount = 4006;

    public const int RevenueCatCustomerUnknown = 4007;
}
