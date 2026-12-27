using System.Diagnostics.CodeAnalysis;
using System.Runtime.ExceptionServices;
using System.Security.Cryptography;
using Microsoft.AspNetCore.DataProtection;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Ai.Settings;

internal sealed class AiKeyProtector(IDataProtectionProvider provider)
{
    // Goes into every ciphertext: with another purpose no stored key is readable any more
    private const string Purpose = "Murmli.AiProviderKeys.v1";

    private readonly IDataProtector protector = provider.CreateProtector(Purpose);

    public string Protect(string apiKey)
    {
        try
        {
            return protector.Protect(apiKey);
        }
        catch (CryptographicException exception) when (IsKeyRingDisturbed(exception))
        {
            ExceptionDispatchInfo.Throw(exception.InnerException!);
            throw;
        }
    }

    // False for a key that was encrypted with a lost key ring
    public bool TryUnprotect(string protectedKey, [NotNullWhen(true)] out string? apiKey)
    {
        try
        {
            apiKey = protector.Unprotect(protectedKey);
            return true;
        }
        catch (CryptographicException exception) when (IsKeyRingDisturbed(exception))
        {
            ExceptionDispatchInfo.Throw(exception.InnerException!);
            throw;
        }
        catch (CryptographicException)
        {
            apiKey = null;
            return false;
        }
    }

    // Data Protection wraps every failure, also that of the query for the key ring, which says nothing about the key
    private static bool IsKeyRingDisturbed(CryptographicException exception) => exception.InnerException?.IsDatabaseDisturbance() == true;
}
