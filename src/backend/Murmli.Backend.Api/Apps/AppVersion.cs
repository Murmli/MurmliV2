using System.Globalization;

namespace Murmli.Backend.Api.Apps;

internal readonly record struct AppVersion(int Major, int Minor, int Patch)
{
    public static AppVersion? Find(string? text) =>
        text?.Split('.', 4) is [var major, var minor, var patch]
        && FindNumber(major) is { } majorNumber
        && FindNumber(minor) is { } minorNumber
        && FindNumber(patch) is { } patchNumber
            ? new AppVersion(majorNumber, minorNumber, patchNumber)
            : null;

    public bool IsOlderThan(AppVersion other) => (Major, Minor, Patch).CompareTo((other.Major, other.Minor, other.Patch)) < 0;

    // Only the one spelling of a number, without leading zeros, so equal versions are equal texts
    private static int? FindNumber(string text) =>
        int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out var number) && number.ToString(CultureInfo.InvariantCulture) == text
            ? number
            : null;
}
