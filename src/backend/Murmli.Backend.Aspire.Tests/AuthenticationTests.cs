using System.Buffers.Text;
using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.JavaScript;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Aspire.Tests.Infrastructure;
using Npgsql;

namespace Murmli.Backend.Aspire.Tests;

[Collection<AppHostCollection>]
public sealed class AuthenticationTests(AppHostFixture appHost) : IDisposable
{
    private readonly string appleBundleIdentifier = appHost.App.Services.GetRequiredService<IConfiguration>()["Apple:BundleIdentifier"]!;

    private readonly string appleServicesId = appHost.App.Services.GetRequiredService<IConfiguration>()["Apple:ServicesId"]!;

    private readonly string adminOrigin = appHost.App.GetEndpoint("admin", "http").GetLeftPart(UriPartial.Authority);

    // Each test decides itself which requests carry the session cookie
    private readonly HttpClient authClient = new(new SocketsHttpHandler { UseCookies = false })
    {
        BaseAddress = appHost.App.GetEndpoint("auth", "http"),
    };

    public void Dispose() => authClient.Dispose();

    [Fact(Timeout = 60_000)]
    public async Task SignUp_Disabled_IsRejected()
    {
        using var response = await authClient.PostAsJsonAsync(
            "/api/auth/sign-up/email",
            new { email = "new-user@murmli.de", password = "new-user-password", name = "New User" },
            TestContext.Current.CancellationToken
        );

        Assert.False(response.IsSuccessStatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task DeleteUser_WithoutServiceKey_ReturnsUnauthorized()
    {
        using var response = await authClient.PostAsJsonAsync(
            "/service/delete-user",
            new { userId = "anything" },
            TestContext.Current.CancellationToken
        );

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_InvalidIdentityToken_IsRejected()
    {
        using var response = await authClient.PostAsJsonAsync(
            "/api/auth/sign-in/social",
            new { provider = "apple", idToken = new { token = "not-a-jwt" } },
            TestContext.Current.CancellationToken
        );

        // 401 instead of 404 shows the provider is configured, a non-JWT token fails before Better Auth fetches Apple's keys
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_TokensForAppAndAdminArea_LeadToSameUser()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();

        using var appSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var appTokenResponse = await GetTokenFromAppAsync(GetSessionToken(appSignInResponse), cancellationToken);
        using var adminSignInResponse = await SignInWithAppleAsync(appleServicesId, subject, adminOrigin, cancellationToken);
        using var adminTokenResponse = await SendAsync(
            HttpMethod.Get,
            "/api/auth/token",
            adminOrigin,
            GetSessionCookie(adminSignInResponse),
            cancellationToken
        );

        Assert.Equal(await ReadUserIdAsync(appTokenResponse, cancellationToken), await ReadUserIdAsync(adminTokenResponse, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_TokenForForeignAudience_ReturnsUnauthorized()
    {
        using var response = await SignInWithAppleAsync(
            "com.example.foreign",
            CreateAppleSubject(),
            origin: null,
            TestContext.Current.CancellationToken
        );

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory(Timeout = 60_000)]
    [InlineData(AppHostFixture.InitialAdminAppleSubject, HttpStatusCode.NoContent)]
    [InlineData(AppHostFixture.InitialAdminGoogleSubject, HttpStatusCode.Forbidden)]
    [InlineData("000002.invented-apple-id.0002", HttpStatusCode.Forbidden)]
    public async Task SignInWithApple_NewAccount_HasAdminAccessOnlyWhenInitialAdminsNameItForApple(
        string subject,
        HttpStatusCode expectedStatusCode
    )
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);
        using var apiClient = appHost.App.CreateHttpClient("api");
        apiClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue(
            "Bearer",
            await ReadAccessTokenAsync(tokenResponse, cancellationToken)
        );
        using var getMeResponse = await apiClient.GetAsync("/v1/users/me", cancellationToken);
        using var adminAccessResponse = await apiClient.GetAsync("/v1/admin/access", cancellationToken);

        Assert.Equal((HttpStatusCode.OK, expectedStatusCode), (getMeResponse.StatusCode, adminAccessResponse.StatusCode));
    }

    [Fact(Timeout = 60_000)]
    public async Task GetToken_InitialAdmin_AddsNothingButTheClaim()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var signInResponse = await SignInWithAppleAsync(
            appleBundleIdentifier,
            AppHostFixture.InitialAdminAppleSubject,
            origin: null,
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal(
            ["aud", "exp", "iat", "initial_admin", "iss", "sub"],
            ReadClaimNames(await ReadAccessTokenAsync(tokenResponse, cancellationToken))
        );
    }

    [Fact(Timeout = 60_000)]
    public async Task GetToken_InitialAdminLookupFails_ReturnsErrorInsteadOfToken()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, CreateAppleSubject(), origin: null, cancellationToken);

        await ExecuteSqlAsync("""ALTER TABLE "better-auth".account RENAME TO unavailable_account""", cancellationToken);
        try
        {
            using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

            Assert.Equal(HttpStatusCode.InternalServerError, tokenResponse.StatusCode);
        }
        finally
        {
            await ExecuteSqlAsync("""ALTER TABLE "better-auth".unavailable_account RENAME TO account""", CancellationToken.None);
        }
    }

    [Theory(Timeout = 60_000)]
    [InlineData("apple:invented-a,", 2)]
    [InlineData("apple:invented-a,facebook:invented-b", 2)]
    [InlineData("google:invented/a", 1)]
    public async Task StartAuth_UnreadableInitialAdmins_FailsWithoutRepeatingThem(string initialAdmins, int unreadableEntry)
    {
        var output = await StartAuthWithoutUrlAsync(initialAdmins, signInWithAppleKey: "none", TestContext.Current.CancellationToken);

        Assert.Contains($"INITIAL_ADMINS is unreadable at entry {unreadableEntry}.", output);
        Assert.DoesNotContain("invented", output);
    }

    [Theory(Timeout = 60_000)]
    [InlineData("invented")]
    // -----BEGIN PRIVATE KEY-----, invented, -----END PRIVATE KEY-----
    [InlineData("LS0tLS1CRUdJTiBQUklWQVRFIEtFWS0tLS0tCmludmVudGVkCi0tLS0tRU5EIFBSSVZBVEUgS0VZLS0tLS0K")]
    public async Task StartAuth_UnreadableSignInWithAppleKey_FailsWithoutRepeatingIt(string signInWithAppleKey)
    {
        var output = await StartAuthWithoutUrlAsync(initialAdmins: "none", signInWithAppleKey, TestContext.Current.CancellationToken);

        Assert.Contains("SIGN_IN_WITH_APPLE_KEY is unreadable.", output);
        Assert.DoesNotContain("invented", output);
        Assert.DoesNotContain(signInWithAppleKey, output);
    }

    [Theory(Timeout = 60_000)]
    [InlineData("none")]
    [InlineData("")]
    [InlineData(" ")]
    public async Task StartAuth_NoInitialAdmins_GetsPastThem(string initialAdmins)
    {
        var output = await StartAuthWithoutUrlAsync(initialAdmins, signInWithAppleKey: "none", TestContext.Current.CancellationToken);

        Assert.Contains("BETTER_AUTH_URL is not set.", output);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_AuthorizationCode_StoresRefreshTokenOnlyEncrypted()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var (authorizationCode, refreshToken) = appHost.AppleTokenServer.CreateAuthorization(subject);

        using var response = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, authorizationCode, cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var storedRefreshToken = await ReadStoredRefreshTokenAsync(subject, cancellationToken);
        Assert.NotNull(storedRefreshToken);
        Assert.DoesNotContain(refreshToken, storedRefreshToken);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_AuthorizationCodeOfAnotherPerson_SucceedsWithoutStoringRefreshToken()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var (authorizationCode, _) = appHost.AppleTokenServer.CreateAuthorization(CreateAppleSubject());

        using var signInResponse = await SignInWithAppleAsync(
            appleBundleIdentifier,
            subject,
            origin: null,
            authorizationCode,
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (signInResponse.StatusCode, tokenResponse.StatusCode));
        Assert.Null(await ReadStoredRefreshTokenAsync(subject, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_AuthorizationCodeRejectedByApple_SucceedsWithoutStoringRefreshToken()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();

        using var signInResponse = await SignInWithAppleAsync(
            appleBundleIdentifier,
            subject,
            origin: null,
            authorizationCode: "code-unknown-to-apple",
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (signInResponse.StatusCode, tokenResponse.StatusCode));
        Assert.Null(await ReadStoredRefreshTokenAsync(subject, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task DeleteMe_RefreshTokenStored_RevokesExactlyThisTokenAndReturnsNoContent()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var (authorizationCode, refreshToken) = appHost.AppleTokenServer.CreateAuthorization(subject);
        var accessToken = await SignInWithAppleFromAppAsync(subject, authorizationCode, cancellationToken);
        var earlierRevocations = appHost.AppleTokenServer.RevokedTokens.Count;

        using var response = await DeleteMeAsync(accessToken, cancellationToken);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal([refreshToken], appHost.AppleTokenServer.RevokedTokens.Skip(earlierRevocations));
        Assert.NotEqual(ReadUserId(accessToken), ReadUserId(await SignInWithAppleFromAppAsync(subject, authorizationCode: null, cancellationToken)));
    }

    [Fact(Timeout = 60_000)]
    public async Task DeleteMe_NoRefreshTokenStored_DeletesUserAndReportsFailedRevocation()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var accessToken = await SignInWithAppleFromAppAsync(subject, authorizationCode: null, cancellationToken);

        await AssertDeletionReportsFailedRevocationAsync(subject, accessToken, cancellationToken);
    }

    [Fact(Timeout = 60_000)]
    public async Task DeleteMe_RefreshTokenNoLongerValid_DeletesUserAndReportsFailedRevocation()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var (authorizationCode, refreshToken) = appHost.AppleTokenServer.CreateAuthorization(subject);
        var accessToken = await SignInWithAppleFromAppAsync(subject, authorizationCode, cancellationToken);
        appHost.AppleTokenServer.InvalidateRefreshToken(refreshToken);

        await AssertDeletionReportsFailedRevocationAsync(subject, accessToken, cancellationToken);
    }

    [Fact(Timeout = 60_000)]
    public async Task DeleteMe_AppleRejectsRevocation_DeletesUserAndReportsFailedRevocation()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var (authorizationCode, _) = appHost.AppleTokenServer.CreateAuthorization(subject);
        var accessToken = await SignInWithAppleFromAppAsync(subject, authorizationCode, cancellationToken);
        appHost.AppleTokenServer.FailNextRevocation();

        await AssertDeletionReportsFailedRevocationAsync(subject, accessToken, cancellationToken);
    }

    [Fact(Timeout = 60_000)]
    public async Task DeleteMe_AppleAnswersTooSlowly_DeletesUserAndReportsFailedRevocation()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var (authorizationCode, refreshToken) = appHost.AppleTokenServer.CreateAuthorization(subject);
        var accessToken = await SignInWithAppleFromAppAsync(subject, authorizationCode, cancellationToken);
        appHost.AppleTokenServer.AnswerSlowlyFor(refreshToken);

        await AssertDeletionReportsFailedRevocationAsync(subject, accessToken, cancellationToken);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_FromApp_ReturnsSessionInHeaderAndBody()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, CreateAppleSubject(), origin: null, cancellationToken);
        var sessionToken = GetSessionToken(signInResponse);
        using var tokenResponse = await GetTokenFromAppAsync(sessionToken, cancellationToken);

        var signIn = await signInResponse.Content.ReadFromJsonAsync<JsonElement>(cancellationToken);
        // The header carries the token of the body plus its signature
        Assert.StartsWith($"{signIn.GetProperty("token").GetString()}.", sessionToken);
        Assert.Equal(HttpStatusCode.OK, tokenResponse.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_FromAdminArea_ExposesNoSessionToScripts()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var response = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("; HttpOnly", Assert.Single(response.Headers.GetValues("Set-Cookie")));
        Assert.False(response.Headers.Contains("set-auth-token"));
        Assert.Empty(await response.Content.ReadAsStringAsync(cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithEmail_UnknownUserFromAdminArea_ReturnsUnauthorized()
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/auth/sign-in/email");
        request.Headers.Add("Origin", adminOrigin);
        request.Content = JsonContent.Create(new { email = "unknown@murmli.de", password = "password" });

        using var response = await authClient.SendAsync(request, TestContext.Current.CancellationToken);

        // 404 would mean the allowlist lacks the endpoint, 403 that trustedOrigins lacks the admin area
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task GetToken_RenewedSessionFromAdminArea_ReturnsOnlyAccessTokenToScripts()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);
        var cookie = GetSessionCookie(signInResponse);
        // Better Auth renews a session older than a day on its next use and then repeats it in the header set-auth-token
        await AgeSessionByTwoDaysAsync(cookie, cancellationToken);

        using var response = await SendAsync(HttpMethod.Get, "/api/auth/token", adminOrigin, cookie, cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("; HttpOnly", Assert.Single(response.Headers.GetValues("Set-Cookie")));
        Assert.False(response.Headers.Contains("set-auth-token"));
        var body = await response.Content.ReadFromJsonAsync<JsonElement>(cancellationToken);
        Assert.Equal(["token"], body.EnumerateObject().Select(property => property.Name));
    }

    [Theory(Timeout = 60_000)]
    [InlineData("/api/auth/get-session")]
    [InlineData("/api/auth/list-sessions")]
    public async Task GetSessions_FromAdminArea_ReturnsNotFound(string path)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);

        using var response = await SendAsync(HttpMethod.Get, path, adminOrigin, GetSessionCookie(signInResponse), cancellationToken);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task GetToken_CookieWithoutOrigin_ReturnsUnauthorized()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);

        using var response = await SendAsync(HttpMethod.Get, "/api/auth/token", origin: null, GetSessionCookie(signInResponse), cancellationToken);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Theory(Timeout = 60_000)]
    [InlineData("https://foreign.example")]
    [InlineData("null")]
    public async Task SignInWithApple_FromForeignOrigin_ReturnsForbiddenWithoutRelease(string origin)
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var preflightResponse = await SendAsync(HttpMethod.Options, "/api/auth/sign-in/social", origin, cookie: null, cancellationToken);
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), origin, cancellationToken);

        Assert.Equal((HttpStatusCode.Forbidden, HttpStatusCode.Forbidden), (preflightResponse.StatusCode, signInResponse.StatusCode));
        Assert.False(preflightResponse.Headers.Contains("Access-Control-Allow-Origin"));
        Assert.False(signInResponse.Headers.Contains("Access-Control-Allow-Origin"));
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithApple_FromAdminArea_IsReleasedWithCredentials()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var preflightResponse = await SendAsync(
            HttpMethod.Options,
            "/api/auth/sign-in/social",
            adminOrigin,
            cookie: null,
            cancellationToken
        );
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);

        Assert.Equal((HttpStatusCode.NoContent, HttpStatusCode.OK), (preflightResponse.StatusCode, signInResponse.StatusCode));
        Assert.Equal("content-type", Assert.Single(preflightResponse.Headers.GetValues("Access-Control-Allow-Headers")));
        Assert.All(
            [preflightResponse, signInResponse],
            response =>
            {
                Assert.Equal(adminOrigin, Assert.Single(response.Headers.GetValues("Access-Control-Allow-Origin")));
                Assert.Equal("true", Assert.Single(response.Headers.GetValues("Access-Control-Allow-Credentials")));
            }
        );
    }

    [Fact(Timeout = 60_000)]
    public async Task SignOut_FromAdminArea_EndsSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);
        var cookie = GetSessionCookie(signInResponse);

        using var tokenResponse = await SendAsync(HttpMethod.Get, "/api/auth/token", adminOrigin, cookie, cancellationToken);
        using var signOutResponse = await SendAsync(HttpMethod.Post, "/api/auth/sign-out", adminOrigin, cookie, cancellationToken);
        using var tokenAfterSignOutResponse = await SendAsync(HttpMethod.Get, "/api/auth/token", adminOrigin, cookie, cancellationToken);

        Assert.Equal(
            (HttpStatusCode.OK, HttpStatusCode.OK, HttpStatusCode.Unauthorized),
            (tokenResponse.StatusCode, signOutResponse.StatusCode, tokenAfterSignOutResponse.StatusCode)
        );
    }

    [Fact(Timeout = 60_000)]
    public async Task SignOut_SessionDeletionFails_ReturnsErrorAndKeepsSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        using var signInResponse = await SignInWithAppleAsync(appleServicesId, CreateAppleSubject(), adminOrigin, cancellationToken);
        var cookie = GetSessionCookie(signInResponse);

        await ExecuteSqlAsync(
            """
            CREATE FUNCTION public.fail_session_deletion() RETURNS trigger LANGUAGE plpgsql
            AS $$ BEGIN RAISE EXCEPTION 'The session deletion failed on purpose'; END $$;
            CREATE TRIGGER fail_session_deletion BEFORE DELETE ON "better-auth".session
            FOR EACH ROW EXECUTE FUNCTION public.fail_session_deletion()
            """,
            cancellationToken
        );
        try
        {
            using var signOutResponse = await SendAsync(HttpMethod.Post, "/api/auth/sign-out", adminOrigin, cookie, cancellationToken);

            Assert.Equal(HttpStatusCode.InternalServerError, signOutResponse.StatusCode);
            Assert.False(signOutResponse.Headers.Contains("Set-Cookie"));
        }
        finally
        {
            await ExecuteSqlAsync("DROP FUNCTION public.fail_session_deletion() CASCADE", CancellationToken.None);
        }

        using var tokenResponse = await SendAsync(HttpMethod.Get, "/api/auth/token", adminOrigin, cookie, cancellationToken);
        Assert.Equal(HttpStatusCode.OK, tokenResponse.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_ConsentRevoked_EndsAllSessionsAndKeepsUser()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var firstSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var secondSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(firstSignInResponse), cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, "consent-revoked", subject, GetNextSecond()),
            cancellationToken
        );
        using var firstTokenAfterRevocationResponse = await GetTokenFromAppAsync(GetSessionToken(firstSignInResponse), cancellationToken);
        using var secondTokenAfterRevocationResponse = await GetTokenFromAppAsync(GetSessionToken(secondSignInResponse), cancellationToken);
        using var newSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var newTokenResponse = await GetTokenFromAppAsync(GetSessionToken(newSignInResponse), cancellationToken);

        Assert.Equal(
            (HttpStatusCode.OK, HttpStatusCode.Unauthorized, HttpStatusCode.Unauthorized),
            (notificationResponse.StatusCode, firstTokenAfterRevocationResponse.StatusCode, secondTokenAfterRevocationResponse.StatusCode)
        );
        Assert.Equal(await ReadUserIdAsync(tokenResponse, cancellationToken), await ReadUserIdAsync(newTokenResponse, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_ConsentRevokedBeforeLatestSignIn_EndsOnlyOlderSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var olderSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        // Milliseconds read as seconds would lie in the far future and end the newer session too
        var revokedAt = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        using var newerSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, "consent-revoked", subject, revokedAt),
            cancellationToken
        );
        using var olderTokenResponse = await GetTokenFromAppAsync(GetSessionToken(olderSignInResponse), cancellationToken);
        using var newerTokenResponse = await GetTokenFromAppAsync(GetSessionToken(newerSignInResponse), cancellationToken);

        Assert.Equal(
            (HttpStatusCode.OK, HttpStatusCode.Unauthorized, HttpStatusCode.OK),
            (notificationResponse.StatusCode, olderTokenResponse.StatusCode, newerTokenResponse.StatusCode)
        );
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_AudienceIsServicesId_EndsSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleServicesId, "consent-revoked", subject, GetNextSecond()),
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.Unauthorized), (notificationResponse.StatusCode, tokenResponse.StatusCode));
    }

    [Theory(Timeout = 60_000)]
    [InlineData("account-deleted", false)]
    [InlineData("account-delete", true)]
    public async Task ReceiveAppleNotification_AccountDeleted_DeletesAccount(string type, bool eventsAsText)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);
        var accessToken = await ReadAccessTokenAsync(tokenResponse, cancellationToken);
        using var getMeResponse = await GetMeAsync(accessToken, cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, type, subject, GetNextSecond(), eventsAsText),
            cancellationToken
        );
        using var newSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var newTokenResponse = await GetTokenFromAppAsync(GetSessionToken(newSignInResponse), cancellationToken);
        // Only after the new sign-in, this request would finish an incomplete deletion itself
        using var getMeAfterDeletionResponse = await GetMeAsync(accessToken, cancellationToken);

        Assert.Equal(
            (HttpStatusCode.OK, HttpStatusCode.OK, HttpStatusCode.Unauthorized),
            (getMeResponse.StatusCode, notificationResponse.StatusCode, getMeAfterDeletionResponse.StatusCode)
        );
        Assert.NotEqual(ReadUserId(accessToken), await ReadUserIdAsync(newTokenResponse, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_AccountDeletedBeforeAccountWasCreated_KeepsAccount()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        var deletedAt = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, "account-deleted", subject, deletedAt),
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);
        using var newSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var newTokenResponse = await GetTokenFromAppAsync(GetSessionToken(newSignInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (notificationResponse.StatusCode, tokenResponse.StatusCode));
        Assert.Equal(await ReadUserIdAsync(tokenResponse, cancellationToken), await ReadUserIdAsync(newTokenResponse, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_FirstDeletionAttemptFails_DeletesAccountOnSecondAttempt()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);
        var accessToken = await ReadAccessTokenAsync(tokenResponse, cancellationToken);
        // The API asks RevenueCat only for an account it knows
        using var getMeResponse = await GetMeAsync(accessToken, cancellationToken);
        var failure = appHost.FailNextRevenueCatRequest();

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, "account-deleted", subject, GetNextSecond()),
            cancellationToken
        );
        using var newSignInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var newTokenResponse = await GetTokenFromAppAsync(GetSessionToken(newSignInResponse), cancellationToken);

        Assert.True(failure.IsCompletedSuccessfully);
        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (getMeResponse.StatusCode, notificationResponse.StatusCode));
        Assert.NotEqual(ReadUserId(accessToken), await ReadUserIdAsync(newTokenResponse, cancellationToken));
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_EmailDisabled_KeepsSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, "email-disabled", subject, GetNextSecond()),
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.OK, HttpStatusCode.OK), (notificationResponse.StatusCode, tokenResponse.StatusCode));
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_ForeignAudience_IsRejectedAndKeepsSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification("com.example.foreign", "consent-revoked", subject, GetNextSecond()),
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.BadRequest, HttpStatusCode.OK), (notificationResponse.StatusCode, tokenResponse.StatusCode));
    }

    [Fact(Timeout = 60_000)]
    public async Task ReceiveAppleNotification_SignedWithForeignKey_IsRejectedAndKeepsSession()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var subject = CreateAppleSubject();
        using var signInResponse = await SignInWithAppleAsync(appleBundleIdentifier, subject, origin: null, cancellationToken);
        using var foreignKey = RSA.Create(2048);

        using var notificationResponse = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, "consent-revoked", subject, GetNextSecond(), signingKey: foreignKey),
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);

        Assert.Equal((HttpStatusCode.BadRequest, HttpStatusCode.OK), (notificationResponse.StatusCode, tokenResponse.StatusCode));
    }

    [Theory(Timeout = 60_000)]
    [InlineData("consent-revoked")]
    [InlineData("account-deleted")]
    public async Task ReceiveAppleNotification_UnknownUser_ReturnsOk(string type)
    {
        using var response = await SendAppleNotificationAsync(
            appHost.CreateAppleNotification(appleBundleIdentifier, type, CreateAppleSubject(), GetNextSecond()),
            TestContext.Current.CancellationToken
        );

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task SignInWithGoogle_InvalidIdToken_IsRejected()
    {
        using var response = await authClient.PostAsJsonAsync(
            "/api/auth/sign-in/social",
            new { provider = "google", idToken = new { token = "not-a-jwt" } },
            TestContext.Current.CancellationToken
        );

        // 401 instead of 404 shows the provider is configured, a non-JWT token fails before Better Auth fetches Google's keys
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact(Timeout = 60_000)]
    public async Task SeedUser_SignInAndDeleteAccount_RemovesUserEverywhere()
    {
        var cancellationToken = TestContext.Current.CancellationToken;

        using var signInResponse = await SignInSeedUserAsync(cancellationToken);
        Assert.Equal(HttpStatusCode.OK, signInResponse.StatusCode);
        var sessionToken = Assert.Single(signInResponse.Headers.GetValues("set-auth-token"));

        using var tokenResponse = await GetTokenFromAppAsync(sessionToken, cancellationToken);
        Assert.Equal(HttpStatusCode.OK, tokenResponse.StatusCode);
        var accessToken = await ReadAccessTokenAsync(tokenResponse, cancellationToken);

        Assert.Equal(["aud", "exp", "iat", "iss", "sub"], ReadClaimNames(accessToken));

        using var apiClient = appHost.App.CreateHttpClient("api");
        apiClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        using var getMeResponse = await apiClient.GetAsync("/v1/users/me", cancellationToken);
        Assert.Equal(HttpStatusCode.OK, getMeResponse.StatusCode);

        using var adminAccessResponse = await apiClient.GetAsync("/v1/admin/access", cancellationToken);
        Assert.Equal(HttpStatusCode.NoContent, adminAccessResponse.StatusCode);

        using var deleteMeResponse = await apiClient.DeleteAsync("/v1/users/me", cancellationToken);
        Assert.Equal(HttpStatusCode.NoContent, deleteMeResponse.StatusCode);

        using var getMeAfterDeletionResponse = await apiClient.GetAsync("/v1/users/me", cancellationToken);
        Assert.Equal(HttpStatusCode.Unauthorized, getMeAfterDeletionResponse.StatusCode);

        using var signInAfterDeletionResponse = await SignInSeedUserAsync(cancellationToken);
        Assert.False(signInAfterDeletionResponse.IsSuccessStatusCode);
    }

    private static string CreateAppleSubject() => Guid.NewGuid().ToString();

    // The current second would lie before a session created in it
    private static long GetNextSecond() => DateTimeOffset.UtcNow.ToUnixTimeSeconds() + 1;

    private static string GetSessionToken(HttpResponseMessage signInResponse) =>
        Assert.Single(signInResponse.Headers.GetValues("set-auth-token"));

    private static string GetSessionCookie(HttpResponseMessage signInResponse) =>
        Assert.Single(signInResponse.Headers.GetValues("Set-Cookie")).Split(';')[0];

    private static async Task<string?> ReadUserIdAsync(HttpResponseMessage tokenResponse, CancellationToken cancellationToken) =>
        ReadUserId(await ReadAccessTokenAsync(tokenResponse, cancellationToken));

    private static string? ReadUserId(string accessToken)
    {
        using var payload = JsonDocument.Parse(Base64Url.DecodeFromChars(accessToken.Split('.')[1]));
        return payload.RootElement.GetProperty("sub").GetString();
    }

    private static string[] ReadClaimNames(string accessToken)
    {
        using var payload = JsonDocument.Parse(Base64Url.DecodeFromChars(accessToken.Split('.')[1]));
        return [.. payload.RootElement.EnumerateObject().Select(claim => claim.Name).Order()];
    }

    private static async Task<string> ReadAccessTokenAsync(HttpResponseMessage tokenResponse, CancellationToken cancellationToken) =>
        (await tokenResponse.Content.ReadFromJsonAsync<JsonElement>(cancellationToken)).GetProperty("token").GetString()!;

    // Without BETTER_AUTH_URL auth ends right after it has read the list and the key, before it touches the database
    private async Task<string> StartAuthWithoutUrlAsync(string initialAdmins, string signInWithAppleKey, CancellationToken cancellationToken)
    {
        var auth = appHost
            .App.Services.GetRequiredService<DistributedApplicationModel>()
            .Resources.OfType<NodeAppResource>()
            .Single(resource => resource.Name == "auth");
        var startInformation = new ProcessStartInfo("node", "src/main.ts")
        {
            WorkingDirectory = auth.WorkingDirectory,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            Environment =
            {
                ["APPLE_BUNDLE_IDENTIFIER"] = "never-used",
                ["APPLE_TEAM_ID"] = "never-used",
                ["INITIAL_ADMINS"] = initialAdmins,
                ["MURMLI_PASSWORD"] = "never-used",
                ["MURMLI_URI"] = "postgresql://never-used",
                ["SIGN_IN_WITH_APPLE_KEY"] = signInWithAppleKey,
                ["SIGN_IN_WITH_APPLE_KEY_ID"] = "never-used",
            },
        };

        var result = await Process.RunAndCaptureTextAsync(startInformation, cancellationToken);

        Assert.Equal(1, result.ExitStatus.ExitCode);
        return result.StandardOutput + result.StandardError;
    }

    private async Task AgeSessionByTwoDaysAsync(string cookie, CancellationToken cancellationToken)
    {
        var agedSessions = await ExecuteSqlAsync(
            """UPDATE "better-auth".session SET "expiresAt" = "expiresAt" - interval '2 days' WHERE token = @token""",
            cancellationToken,
            // The cookie carries the stored token plus its signature
            new NpgsqlParameter("token", cookie.Split('=', 2)[1].Split('.')[0])
        );
        Assert.Equal(1, agedSessions);
    }

    private async Task<int> ExecuteSqlAsync(string sql, CancellationToken cancellationToken, params NpgsqlParameter[] parameters)
    {
        await using var connection = new NpgsqlConnection(await appHost.App.GetConnectionStringAsync("murmli", cancellationToken));
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(sql, connection);
        command.Parameters.AddRange(parameters);
        return await command.ExecuteNonQueryAsync(cancellationToken);
    }

    private async Task<string?> ReadStoredRefreshTokenAsync(string subject, CancellationToken cancellationToken)
    {
        await using var connection = new NpgsqlConnection(await appHost.App.GetConnectionStringAsync("murmli", cancellationToken));
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(
            """SELECT "refreshToken" FROM "better-auth".account WHERE "providerId" = 'apple' AND "accountId" = @subject""",
            connection
        );
        command.Parameters.AddWithValue("subject", subject);
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        Assert.True(await reader.ReadAsync(cancellationToken));
        return reader.IsDBNull(0) ? null : reader.GetString(0);
    }

    private async Task AssertDeletionReportsFailedRevocationAsync(string subject, string accessToken, CancellationToken cancellationToken)
    {
        using var response = await DeleteMeAsync(accessToken, cancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("""{"appleRevocationFailed":true}""", await response.Content.ReadAsStringAsync(cancellationToken));
        Assert.NotEqual(ReadUserId(accessToken), ReadUserId(await SignInWithAppleFromAppAsync(subject, authorizationCode: null, cancellationToken)));
    }

    private Task<HttpResponseMessage> SignInSeedUserAsync(CancellationToken cancellationToken) =>
        authClient.PostAsJsonAsync("/api/auth/sign-in/email", new { email = "test@murmli.de", password = "password" }, cancellationToken);

    private async Task<string> SignInWithAppleFromAppAsync(string subject, string? authorizationCode, CancellationToken cancellationToken)
    {
        using var signInResponse = await SignInWithAppleAsync(
            appleBundleIdentifier,
            subject,
            origin: null,
            authorizationCode,
            cancellationToken
        );
        using var tokenResponse = await GetTokenFromAppAsync(GetSessionToken(signInResponse), cancellationToken);
        return await ReadAccessTokenAsync(tokenResponse, cancellationToken);
    }

    private Task<HttpResponseMessage> SignInWithAppleAsync(
        string audience,
        string subject,
        string? origin,
        CancellationToken cancellationToken
    ) => SignInWithAppleAsync(audience, subject, origin, authorizationCode: null, cancellationToken);

    private async Task<HttpResponseMessage> SignInWithAppleAsync(
        string audience,
        string subject,
        string? origin,
        string? authorizationCode,
        CancellationToken cancellationToken
    )
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/auth/sign-in/social");
        var idToken = new { token = appHost.CreateAppleToken(audience, subject) };
        request.Content = authorizationCode is null
            ? JsonContent.Create(new { provider = "apple", idToken })
            : JsonContent.Create(
                new
                {
                    provider = "apple",
                    idToken,
                    additionalData = new { authorizationCode },
                }
            );
        if (origin is not null)
        {
            request.Headers.Add("Origin", origin);
        }

        return await authClient.SendAsync(request, cancellationToken);
    }

    private Task<HttpResponseMessage> SendAppleNotificationAsync(string payload, CancellationToken cancellationToken) =>
        authClient.PostAsJsonAsync("/apple/notifications", new { payload }, cancellationToken);

    private async Task<HttpResponseMessage> GetMeAsync(string accessToken, CancellationToken cancellationToken)
    {
        using var apiClient = appHost.App.CreateHttpClient("api");
        apiClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return await apiClient.GetAsync("/v1/users/me", cancellationToken);
    }

    private async Task<HttpResponseMessage> DeleteMeAsync(string accessToken, CancellationToken cancellationToken)
    {
        using var apiClient = appHost.App.CreateHttpClient("api");
        apiClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return await apiClient.DeleteAsync("/v1/users/me", cancellationToken);
    }

    private async Task<HttpResponseMessage> GetTokenFromAppAsync(string sessionToken, CancellationToken cancellationToken)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/api/auth/token");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", sessionToken);
        return await authClient.SendAsync(request, cancellationToken);
    }

    private async Task<HttpResponseMessage> SendAsync(
        HttpMethod method,
        string path,
        string? origin,
        string? cookie,
        CancellationToken cancellationToken
    )
    {
        using var request = new HttpRequestMessage(method, path);
        if (origin is not null)
        {
            request.Headers.Add("Origin", origin);
        }

        if (cookie is not null)
        {
            request.Headers.Add("Cookie", cookie);
        }

        return await authClient.SendAsync(request, cancellationToken);
    }
}
