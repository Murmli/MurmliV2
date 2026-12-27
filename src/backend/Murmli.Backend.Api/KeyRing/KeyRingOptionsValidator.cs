using Microsoft.Extensions.Options;

namespace Murmli.Backend.Api.KeyRing;

internal sealed class KeyRingOptionsValidator : IValidateOptions<KeyRingOptions>
{
    public ValidateOptionsResult Validate(string? name, KeyRingOptions options)
    {
        using var certificate = KeyRingCertificate.Find(options.Certificate);
        return certificate is null
            ? ValidateOptionsResult.Fail(
                $"{KeyRingOptions.SectionName}:{nameof(KeyRingOptions.Certificate)} must be a base64 encoded PKCS#12 file with an RSA private key and without a password."
            )
            : ValidateOptionsResult.Success;
    }
}
