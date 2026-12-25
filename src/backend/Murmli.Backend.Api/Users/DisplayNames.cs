using System.Buffers;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace Murmli.Backend.Api.Users;

internal static class DisplayNames
{
    public const int MaximumLength = 40;

    public const string Empty = "empty";

    public const string TooLong = "tooLong";

    public const string InvalidCharacters = "invalidCharacters";

    public static string CreateRandom() => $"Murmli {RandomNumberGenerator.GetInt32(1000, 10000)}";

    public static bool TryNormalize(string input, out string displayName, [NotNullWhen(false)] out string? reason)
    {
        displayName = "";
        // Normalizing a long run of combining marks takes quadratic time. Composition shortens a text at most to a quarter
        if (input.Trim().Length > 4 * MaximumLength)
        {
            reason = TooLong;
            return false;
        }

        // string.Normalize throws on unpaired surrogates and on the noncharacter U+FFFE
        if (CannotBeNormalized(input))
        {
            reason = InvalidCharacters;
            return false;
        }

        var normalized = input.Normalize(NormalizationForm.FormC).Trim();
        reason = normalized switch
        {
            "" => Empty,
            { Length: > MaximumLength } => TooLong,
            _ when normalized.Any(IsInvalidCharacter) => InvalidCharacters,
            _ => null,
        };
        if (reason is not null)
        {
            return false;
        }

        displayName = normalized;
        return true;
    }

    private static bool CannotBeNormalized(string input)
    {
        var remaining = input.AsSpan();
        while (!remaining.IsEmpty)
        {
            if (Rune.DecodeFromUtf16(remaining, out var rune, out var consumed) != OperationStatus.Done || rune.Value == 0xFFFE)
            {
                return true;
            }

            remaining = remaining[consumed..];
        }

        return false;
    }

    private static bool IsInvalidCharacter(char character) =>
        char.GetUnicodeCategory(character) is UnicodeCategory.Control or UnicodeCategory.LineSeparator or UnicodeCategory.ParagraphSeparator
        || IsBidirectionalFormatting(character);

    private static bool IsBidirectionalFormatting(char character) => character is (>= '\u202A' and <= '\u202E') or (>= '\u2066' and <= '\u2069');
}
