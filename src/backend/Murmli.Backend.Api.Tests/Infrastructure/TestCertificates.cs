using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class TestCertificates
{
    private const string SubjectName = "CN=murmli-test";

    public static string CreateWithRsaKey(string? password = null)
    {
        using var key = RSA.Create(2048);
        return Export(new CertificateRequest(SubjectName, key, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1), password);
    }

    public static string CreateWithEcdsaKey()
    {
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        return Export(new CertificateRequest(SubjectName, key, HashAlgorithmName.SHA256), password: null);
    }

    private static string Export(CertificateRequest request, string? password)
    {
        using var certificate = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddDays(-1), DateTimeOffset.UtcNow.AddYears(1));
        return Convert.ToBase64String(certificate.Export(X509ContentType.Pkcs12, password));
    }
}
