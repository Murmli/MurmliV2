using System.Text.Json;

namespace Murmli.Backend.Billing.RevenueCat;

internal sealed record RevenueCatEventContent(string EventId, string EventType, IReadOnlyList<Guid> AccountIds)
{
    private const int MaximumEventIdLength = 200;

    private static readonly string[] CustomerIdFields = ["app_user_id", "original_app_user_id", "aliases", "transferred_from", "transferred_to"];

    // Null for a body that does not hold a usable event
    public static RevenueCatEventContent? Read(byte[] body)
    {
        try
        {
            using var document = JsonDocument.Parse(body);
            var content = document.RootElement.GetProperty("event");
            var eventId = content.GetProperty("id").GetString();
            // PostgreSQL stores no null character in text
            if (eventId is not { Length: > 0 and <= MaximumEventIdLength } || eventId.Contains('\0'))
            {
                return null;
            }

            return new RevenueCatEventContent(
                eventId,
                content.TryGetProperty("type", out var type) && type.ValueKind == JsonValueKind.String ? type.GetString()! : "",
                [.. CustomerIdFields.SelectMany(field => ReadAccountIds(content, field)).Distinct()]
            );
        }
        catch (Exception exception) when (exception is JsonException or InvalidOperationException or KeyNotFoundException)
        {
            return null;
        }
    }

    private static IEnumerable<Guid> ReadAccountIds(JsonElement content, string field)
    {
        if (!content.TryGetProperty(field, out var value))
        {
            return [];
        }

        return (value.ValueKind == JsonValueKind.Array ? value.EnumerateArray().ToArray() : [value])
            .Where(customerId => customerId.ValueKind == JsonValueKind.String)
            .Select(customerId => Guid.TryParseExact(customerId.GetString(), "D", out var accountId) ? accountId : (Guid?)null)
            .OfType<Guid>();
    }
}
