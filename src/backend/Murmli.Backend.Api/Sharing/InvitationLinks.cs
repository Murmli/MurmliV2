using System.Buffers.Text;
using System.Security.Cryptography;
using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.Sharing;

internal sealed class InvitationLinks(IOptions<SharingOptions> options)
{
    private const int SecretByteCount = 32;

    // The secret travels in the fragment, which clients never send to a server
    public (byte[] SecretHash, string Link) Create()
    {
        var secret = RandomNumberGenerator.GetBytes(SecretByteCount);
        var link = new Uri(options.Value.InvitationLinkBaseAddress!, "invite").AbsoluteUri + "#" + Base64Url.EncodeToString(secret);
        return (SHA256.HashData(secret), link);
    }
}
