using System.Security.Cryptography;
using Microsoft.AspNetCore.DataProtection;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

// Fails like Data Protection does while its key ring cannot be read from the database
internal sealed class DisturbedDataProtectionProvider : IDataProtectionProvider
{
    private readonly EphemeralDataProtectionProvider provider = new();

    public bool IsDisturbed { get; set; }

    public IDataProtector CreateProtector(string purpose) => new DisturbedDataProtector(this, provider.CreateProtector(purpose));

    private sealed class DisturbedDataProtector(DisturbedDataProtectionProvider owner, IDataProtector protector) : IDataProtector
    {
        public IDataProtector CreateProtector(string purpose) => new DisturbedDataProtector(owner, protector.CreateProtector(purpose));

        public byte[] Protect(byte[] plaintext)
        {
            ThrowIfDisturbed();
            return protector.Protect(plaintext);
        }

        public byte[] Unprotect(byte[] protectedData)
        {
            ThrowIfDisturbed();
            return protector.Unprotect(protectedData);
        }

        private void ThrowIfDisturbed()
        {
            if (owner.IsDisturbed)
            {
                throw new CryptographicException(
                    "The key ring could not be read on purpose.",
                    new NpgsqlException("The connection was lost on purpose.", new IOException())
                );
            }
        }
    }
}
