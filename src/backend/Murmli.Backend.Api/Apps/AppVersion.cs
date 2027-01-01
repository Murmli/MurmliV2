namespace Murmli.Backend.Api.Apps;

internal static class AppVersion
{
    // Only the one spelling of three numbers, without leading zeros, so equal versions are equal texts
    public static Version? Find(string? text) =>
        Version.TryParse(text, out var version) && version is { Build: >= 0, Revision: < 0 } && version.ToString() == text ? version : null;
}
