using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace Murmli.Backend.Api.KeyRing;

internal static class KeyRingCertificate
{
    public static X509Certificate2? Find(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return null;
        }

        X509Certificate2 certificate;
        try
        {
            certificate = X509CertificateLoader.LoadPkcs12(Convert.FromBase64String(value), password: null);
        }
        catch (Exception exception) when (exception is FormatException or CryptographicException)
        {
            return null;
        }

        using var privateKey = certificate.GetRSAPrivateKey();
        if (privateKey is not null)
        {
            return certificate;
        }

        certificate.Dispose();
        return null;
    }
}
