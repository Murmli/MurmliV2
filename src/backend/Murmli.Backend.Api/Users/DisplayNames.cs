using System.Security.Cryptography;

namespace Murmli.Backend.Api.Users;

internal static class DisplayNames
{
    public const int MaximumLength = 40;

    public static string CreateRandom() => $"Murmli {RandomNumberGenerator.GetInt32(1000, 10000)}";
}
