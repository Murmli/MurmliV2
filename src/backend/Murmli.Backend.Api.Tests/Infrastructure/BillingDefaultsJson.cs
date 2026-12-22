using System.Text.Json.Nodes;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class BillingDefaultsJson
{
    public static string With(string overrides)
    {
        var defaults = JsonNode.Parse(ApiHost.BillingDefaults)!.AsObject();
        foreach (var (name, value) in JsonNode.Parse(overrides)!.AsObject())
        {
            defaults[name] = value?.DeepClone();
        }

        return defaults.ToJsonString();
    }
}
