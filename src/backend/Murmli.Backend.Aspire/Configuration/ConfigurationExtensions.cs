namespace Murmli.Backend.Aspire.Configuration;

internal static class ConfigurationExtensions
{
    public static string GetRequiredConfigurationValue(this IDistributedApplicationBuilder builder, string key)
    {
        var value = builder.Configuration[key];
        if (string.IsNullOrWhiteSpace(value))
        {
            throw new InvalidOperationException($"The configuration value {key} is not set.");
        }

        return value;
    }
}
