using Thinktecture;

namespace Murmli.Backend.Billing.Diagnostics;

[SmartEnum<string>]
internal partial class RevenueCatEventOutcome
{
    public static readonly RevenueCatEventOutcome Processed = new("processed");

    public static readonly RevenueCatEventOutcome Duplicate = new("duplicate");

    public static readonly RevenueCatEventOutcome Deferred = new("deferred");

    public static readonly RevenueCatEventOutcome Unreadable = new("unreadable");
}
