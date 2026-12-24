using System.Buffers.Binary;
using System.Buffers.Text;
using System.Diagnostics.CodeAnalysis;
using Murmli.Backend.Billing.Credits;

namespace Murmli.Backend.Api.Credits;

internal static class CreditBookingCursor
{
    private const int TimeLength = sizeof(long);

    private const int Length = TimeLength + 16;

    private static readonly long MaximumTime = DateTimeOffset.MaxValue.ToUnixTimeMilliseconds();

    public static string Encode(CreditBookingEntry booking)
    {
        Span<byte> bytes = stackalloc byte[Length];
        BinaryPrimitives.WriteInt64BigEndian(bytes, booking.BookedAt.ToUnixTimeMilliseconds());
        booking.Id.TryWriteBytes(bytes[TimeLength..]);
        return Base64Url.EncodeToString(bytes);
    }

    public static bool TryDecode(string cursor, [NotNullWhen(true)] out CreditBookingPosition? position)
    {
        position = null;
        // DecodeFromChars throws on invalid characters
        if (!Base64Url.IsValid(cursor, out var length) || length != Length)
        {
            return false;
        }

        Span<byte> bytes = stackalloc byte[Length];
        Base64Url.DecodeFromChars(cursor, bytes);
        var time = BinaryPrimitives.ReadInt64BigEndian(bytes);
        if (time < 0 || time > MaximumTime)
        {
            return false;
        }

        position = new CreditBookingPosition(DateTimeOffset.FromUnixTimeMilliseconds(time), new Guid(bytes[TimeLength..]));
        return true;
    }
}
