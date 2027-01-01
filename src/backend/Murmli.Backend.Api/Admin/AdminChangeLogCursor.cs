using System.Buffers.Binary;
using System.Buffers.Text;
using System.Diagnostics.CodeAnalysis;

namespace Murmli.Backend.Api.Admin;

internal static class AdminChangeLogCursor
{
    private const int TimeLength = sizeof(long);

    private const int Length = TimeLength + 16;

    public static string Encode(AdminChangeLogPosition position)
    {
        Span<byte> bytes = stackalloc byte[Length];
        // Ticks, as the database keeps microseconds: with milliseconds the next page would miss changes
        BinaryPrimitives.WriteInt64BigEndian(bytes, position.ChangedAt.UtcTicks);
        position.Id.TryWriteBytes(bytes[TimeLength..]);
        return Base64Url.EncodeToString(bytes);
    }

    public static bool TryDecode(string cursor, [NotNullWhen(true)] out AdminChangeLogPosition? position)
    {
        position = null;
        // DecodeFromChars throws on invalid characters
        if (!Base64Url.IsValid(cursor, out var length) || length != Length)
        {
            return false;
        }

        Span<byte> bytes = stackalloc byte[Length];
        Base64Url.DecodeFromChars(cursor, bytes);
        var ticks = BinaryPrimitives.ReadInt64BigEndian(bytes);
        if (ticks < DateTimeOffset.MinValue.Ticks || ticks > DateTimeOffset.MaxValue.Ticks)
        {
            return false;
        }

        position = new AdminChangeLogPosition(new DateTimeOffset(ticks, TimeSpan.Zero), new Guid(bytes[TimeLength..]));
        return true;
    }
}
