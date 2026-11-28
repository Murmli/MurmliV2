using System.Collections.Frozen;
using System.Diagnostics.CodeAnalysis;
using System.Text.Json;
using Murmli.Backend.Sync.Extensions;

namespace Murmli.Backend.Sync.DataTypes;

internal sealed class KeyListFieldType(FrozenSet<string> keys) : SyncFieldType<string[]>
{
    internal override string[] DefaultOnCreate => [];

    internal override bool IsNullable => false;

    internal override bool TryRead(JsonElement element, [MaybeNullWhen(false)] out string[] value)
    {
        value = null;
        if (element.ValueKind != JsonValueKind.Array)
        {
            return false;
        }

        var readKeys = new List<string>(element.GetArrayLength());
        var seenKeys = new HashSet<string>(StringComparer.Ordinal);
        foreach (var item in element.EnumerateArray())
        {
            if (!item.TryGetReadableString(out var key) || !keys.Contains(key) || !seenKeys.Add(key))
            {
                return false;
            }

            readKeys.Add(key);
        }

        value = [.. readKeys];
        return true;
    }

    internal override void Write(Utf8JsonWriter writer, string[] value)
    {
        writer.WriteStartArray();
        foreach (var key in value)
        {
            writer.WriteStringValue(key);
        }

        writer.WriteEndArray();
    }
}
