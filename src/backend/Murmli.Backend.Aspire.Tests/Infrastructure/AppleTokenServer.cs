using System.Buffers.Text;
using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;

namespace Murmli.Backend.Aspire.Tests.Infrastructure;

// Stands in for Apple's endpoints /auth/token and /auth/revoke
public sealed class AppleTokenServer(Func<string, string, string> createIdentityToken) : IAsyncDisposable
{
    public const string KeyId = "MURMLITEST";

    private readonly ECDsa key = ECDsa.Create(ECCurve.NamedCurves.nistP256);

    private readonly WebApplication application = WebApplication.CreateSlimBuilder().Build();

    private readonly ConcurrentDictionary<string, (string Subject, string RefreshToken)> authorizations = new();

    private readonly ConcurrentDictionary<string, string> subjectsByValidRefreshToken = new();

    private readonly ConcurrentQueue<string> revokedTokens = new();

    private string clientId = null!;

    private string teamId = null!;

    private bool failsNextRevocation;

    private string? slowRefreshToken;

    public IReadOnlyCollection<string> RevokedTokens => revokedTokens;

    public string CreateKeyFileAsBase64() => Convert.ToBase64String(Encoding.ASCII.GetBytes(key.ExportPkcs8PrivateKeyPem()));

    public async Task<string> StartAsync(IConfiguration configuration, CancellationToken cancellationToken)
    {
        clientId = configuration["Apple:BundleIdentifier"]!;
        teamId = configuration["Apple:TeamId"]!;
        application.Urls.Add("http://127.0.0.1:0");
        application.MapPost("/auth/token", (HttpRequest request) => AnswerAsync(request, GrantTokens));
        application.MapPost("/auth/revoke", (HttpRequest request) => AnswerAsync(request, Revoke));
        await application.StartAsync(cancellationToken);
        return application.Urls.Single();
    }

    public (string AuthorizationCode, string RefreshToken) CreateAuthorization(string subject)
    {
        var authorizationCode = $"code-{Guid.NewGuid()}";
        var refreshToken = $"refresh-token-{Guid.NewGuid()}";
        authorizations[authorizationCode] = (subject, refreshToken);
        return (authorizationCode, refreshToken);
    }

    public void InvalidateRefreshToken(string refreshToken) => Assert.True(subjectsByValidRefreshToken.TryRemove(refreshToken, out _));

    public void FailNextRevocation() => failsNextRevocation = true;

    public void AnswerSlowlyFor(string refreshToken) => slowRefreshToken = refreshToken;

    public async ValueTask DisposeAsync()
    {
        await application.DisposeAsync();
        key.Dispose();
    }

    private async Task<IResult> AnswerAsync(HttpRequest request, Func<IFormCollection, IResult> answer)
    {
        var form = await request.ReadFormAsync(request.HttpContext.RequestAborted);
        if (form.Any(field => field.Value == slowRefreshToken))
        {
            // One answer stays within the 5 seconds auth waits for a revocation, the two it needs do not
            await Task.Delay(TimeSpan.FromSeconds(4), request.HttpContext.RequestAborted);
        }

        return form["client_id"] == clientId && IsClientSecretValid(form["client_secret"].ToString()) ? answer(form) : Reject("invalid_client");
    }

    private IResult GrantTokens(IFormCollection form)
    {
        switch (form["grant_type"].ToString())
        {
            // The app names no redirect address when it signs in, Apple then accepts none here either
            case "authorization_code"
                when !form.ContainsKey("redirect_uri") && authorizations.TryRemove(form["code"].ToString(), out var authorization):
                subjectsByValidRefreshToken[authorization.RefreshToken] = authorization.Subject;
                return Results.Json(
                    new { refresh_token = authorization.RefreshToken, id_token = createIdentityToken(clientId, authorization.Subject) }
                );
            case "refresh_token" when subjectsByValidRefreshToken.TryGetValue(form["refresh_token"].ToString(), out var subject):
                return Results.Json(new { id_token = createIdentityToken(clientId, subject) });
            default:
                return Reject("invalid_grant");
        }
    }

    private IResult Revoke(IFormCollection form)
    {
        if (form["token_type_hint"] != "refresh_token" || Interlocked.Exchange(ref failsNextRevocation, false))
        {
            return Reject("invalid_request");
        }

        // Like Apple it also confirms the revocation of a token that is unknown or no longer valid
        var token = form["token"].ToString();
        subjectsByValidRefreshToken.TryRemove(token, out _);
        revokedTokens.Enqueue(token);
        return Results.Ok();
    }

    private bool IsClientSecretValid(string clientSecret)
    {
        if (
            clientSecret.Split('.') is not [var header, var payload, var signature]
            || !key.VerifyData(Encoding.ASCII.GetBytes($"{header}.{payload}"), Base64Url.DecodeFromChars(signature), HashAlgorithmName.SHA256)
        )
        {
            return false;
        }

        var claims = Decode<ClientSecretClaims>(payload);
        var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        return Decode<ClientSecretHeader>(header) == new ClientSecretHeader("ES256", KeyId)
            && (claims.Iss, claims.Sub, claims.Aud) == (teamId, clientId, "https://appleid.apple.com")
            && now - claims.Iat is >= 0 and < 60
            && claims.Exp - now is > 0 and <= 600;

        static T Decode<T>(string part) => JsonSerializer.Deserialize<T>(Base64Url.DecodeFromChars(part), JsonSerializerOptions.Web)!;
    }

    private static IResult Reject(string error) => Results.Json(new { error }, statusCode: StatusCodes.Status400BadRequest);

    private sealed record ClientSecretHeader(string Alg, string Kid);

    private sealed record ClientSecretClaims(string Iss, string Sub, string Aud, long Iat, long Exp);
}
