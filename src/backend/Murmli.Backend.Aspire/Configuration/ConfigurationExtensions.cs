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

    // The API and auth read "none" as no value: Aspire reports a missing parameter as an error, and Container Apps refuses an empty secret
    public static IResourceBuilder<ParameterResource> AddOptionalSecretParameter(this IDistributedApplicationBuilder builder, string name)
    {
        // The overload with a callback ignores the configuration, elsewhere Aspire accepts both spellings by itself
        string[] keys = [$"Parameters:{name}", $"Parameters:{name.Replace('-', '_')}"];
        return builder.AddParameter(
            name,
            () => keys.Select(key => builder.Configuration[key]).FirstOrDefault(value => !string.IsNullOrWhiteSpace(value)) ?? "none",
            secret: true
        );
    }
}
