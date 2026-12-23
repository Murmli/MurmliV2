using System.Buffers.Text;
using System.Diagnostics.CodeAnalysis;
using System.Security.Cryptography;
using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Sharing;

internal sealed class InvitationLinks(IOptions<SharingOptions> options)
{
    private const int SecretByteCount = 32;

    private const int SecretLength = 43;

    public static bool TryHash(string secret, [NotNullWhen(true)] out byte[]? secretHash)
    {
        Span<byte> secretBytes = stackalloc byte[SecretByteCount];
        if (
            secret.Length != SecretLength
            // TryDecodeFromChars throws on invalid characters
            || !Base64Url.IsValid(secret)
            || !Base64Url.TryDecodeFromChars(secret, secretBytes, out var writtenByteCount)
            || writtenByteCount != SecretByteCount
        )
        {
            secretHash = null;
            return false;
        }

        secretHash = SHA256.HashData(secretBytes);
        return true;
    }

    // The secret travels in the fragment, which clients never send to a server
    public (byte[] SecretHash, string Link) Create(string path)
    {
        var secret = RandomNumberGenerator.GetBytes(SecretByteCount);
        var link = new Uri(options.Value.InvitationLinkBaseAddress!, path).AbsoluteUri + "#" + Base64Url.EncodeToString(secret);
        return (SHA256.HashData(secret), link);
    }
}
