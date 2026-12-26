namespace Murmli.Backend.Api.Extensions;

internal static class StringExtensions
{
    // For a pattern with the escape character '\\'
    public static string EscapeLikePattern(this string text) => text.Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_");
}
