using System.Text.Json;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Settings;

namespace Murmli.Backend.Billing.Configuration;

internal sealed class BillingDefaults(IOptions<BillingOptions> options)
{
    private static readonly JsonDocumentOptions DocumentOptions = new() { AllowDuplicateProperties = false };

    // BillingOptionsValidator has accepted the options by the time Value returns, so every name has a text
    private readonly Dictionary<string, string?> values = Parse(options.Value.Defaults)!;

    public IReadOnlyList<BillingSetting> Settings => field ??= BillingSettings.GetAll(values.Keys);

    public bool Contains(string settingName) => values.ContainsKey(settingName);

    public BillingSetting? Find(string settingName) => Settings.SingleOrDefault(setting => setting.Name == settingName);

    public string Get(BillingSetting setting) => values[setting.Name]!;

    // Null for anything but a JSON object with unique names; a value that is no text, number or boolean becomes null
    public static Dictionary<string, string?>? Parse(string? defaults)
    {
        try
        {
            using var document = JsonDocument.Parse(defaults ?? "", DocumentOptions);
            return document.RootElement.ValueKind == JsonValueKind.Object
                ? document.RootElement.EnumerateObject().ToDictionary(property => property.Name, property => ReadText(property.Value))
                : null;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static string? ReadText(JsonElement value) =>
        value.ValueKind switch
        {
            JsonValueKind.String => value.GetString(),
            JsonValueKind.Number or JsonValueKind.True or JsonValueKind.False => value.GetRawText(),
            _ => null,
        };
}
