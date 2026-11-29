using System.Text.Json;

namespace Murmli.Backend.Sync.DataTypes;

internal sealed class NullableBooleanFieldType : SyncFieldType<bool?>
{
    internal override bool? DefaultOnCreate => null;

    internal override bool IsNullable => true;

    internal override bool TryRead(JsonElement element, out bool? value)
    {
        value = element.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            _ => null,
        };
        return element.ValueKind is JsonValueKind.True or JsonValueKind.False or JsonValueKind.Null;
    }

    internal override void Write(Utf8JsonWriter writer, bool? value)
    {
        if (value is { } boolean)
        {
            writer.WriteBooleanValue(boolean);
        }
        else
        {
            writer.WriteNullValue();
        }
    }
}
