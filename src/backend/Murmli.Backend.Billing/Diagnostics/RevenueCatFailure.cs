using Thinktecture;

namespace Murmli.Backend.Billing.Diagnostics;

[SmartEnum<string>]
internal partial class RevenueCatFailure
{
    public static readonly RevenueCatFailure RateLimited = new("rateLimited");

    public static readonly RevenueCatFailure Locked = new("locked");

    public static readonly RevenueCatFailure ServerError = new("serverError");

    public static readonly RevenueCatFailure Timeout = new("timeout");

    public static readonly RevenueCatFailure Unreachable = new("unreachable");

    public static readonly RevenueCatFailure Unreadable = new("unreadable");

    public static readonly RevenueCatFailure Rejected = new("rejected");
}
