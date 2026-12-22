namespace Murmli.Backend.Billing.RevenueCat;

public sealed class RevenueCatUnavailableException(TimeSpan? retryAfter) : Exception("RevenueCat gave no usable answer.")
{
    // Only set when the rate limit of the project is reached
    public TimeSpan? RetryAfter { get; } = retryAfter;
}
