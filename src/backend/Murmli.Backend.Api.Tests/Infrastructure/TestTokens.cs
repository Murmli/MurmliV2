using System.Security.Cryptography;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class TestTokens
{
    public const string Issuer = "https://auth.test";

    public const string Audience = "murmli-api";

    private static readonly byte[] SigningKey = RandomNumberGenerator.GetBytes(32);

    public static string SigningKeyBase64 { get; } = Convert.ToBase64String(SigningKey);

    public static string Create(
        string authUserId,
        string audience = Audience,
        DateTimeOffset? issuedAt = null,
        object? initialAdmin = null
    )
    {
        var claims = new Dictionary<string, object> { ["sub"] = authUserId };
        if (initialAdmin is not null)
        {
            claims["initial_admin"] = initialAdmin;
        }

        return Create(claims, audience, issuedAt);
    }

    public static string CreateWithoutSubject() => Create([], Audience, issuedAt: null);

    public static string CreateExpired(string authUserId) =>
        Create(new Dictionary<string, object> { ["sub"] = authUserId }, Audience, issuedAt: null, validFrom: DateTime.UtcNow.AddHours(-2));

    private static string Create(Dictionary<string, object> claims, string audience, DateTimeOffset? issuedAt, DateTime? validFrom = null)
    {
        var notBefore = validFrom ?? DateTime.UtcNow;
        return new JsonWebTokenHandler().CreateToken(
            new SecurityTokenDescriptor
            {
                Issuer = Issuer,
                Audience = audience,
                Claims = claims,
                IssuedAt = issuedAt?.UtcDateTime ?? notBefore,
                NotBefore = notBefore,
                Expires = notBefore.AddHours(1),
                SigningCredentials = new SigningCredentials(
                    new SymmetricSecurityKey(SigningKey),
                    SecurityAlgorithms.HmacSha256
                ),
            }
        );
    }
}
