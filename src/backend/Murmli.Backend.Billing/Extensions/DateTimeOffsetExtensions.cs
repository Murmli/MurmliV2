namespace Murmli.Backend.Billing.Extensions;

internal static class DateTimeOffsetExtensions
{
    public static DateTimeOffset TruncateToMilliseconds(this DateTimeOffset value) =>
        DateTimeOffset.FromUnixTimeMilliseconds(value.ToUnixTimeMilliseconds());
}
