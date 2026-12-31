using System.Buffers.Text;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.JavaScript;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;

namespace Murmli.Backend.Aspire.Tests.Infrastructure;

public sealed class AppHostFixture : IAsyncLifetime
{
    public const string InitialAdminAppleSubject = "000001.invented-apple-id.0001";

    public const string InitialAdminGoogleSubject = "100000000000000000001";

    private const string AppleIssuer = "https://appleid.apple.com";

    private const string AppleKeyId = "murmli-test-apple-key";

    private readonly RSA appleKey = RSA.Create(2048);

    // Stands in for RevenueCat, which the API asks to delete the customer of a deleted account
    private readonly WebApplication revenueCat = WebApplication.CreateSlimBuilder().Build();

    private TaskCompletionSource? pendingRevenueCatFailure;

    public AppHostFixture() => AppleTokenServer = new AppleTokenServer(CreateAppleToken);

    public AppleTokenServer AppleTokenServer { get; }

    public DistributedApplication App { get; private set; } = null!;

    public string CreateAppleToken(string audience, string subject)
    {
        var issuedAt = DateTimeOffset.UtcNow;
        return CreateSignedToken(
            new
            {
                iss = AppleIssuer,
                aud = audience,
                sub = subject,
                iat = issuedAt.ToUnixTimeSeconds(),
                exp = issuedAt.AddMinutes(10).ToUnixTimeSeconds(),
            },
            appleKey
        );
    }

    public string CreateAppleNotification(
        string audience,
        string type,
        string subject,
        long eventTime,
        bool eventsAsText = false,
        RSA? signingKey = null
    )
    {
        var events = new
        {
            type,
            sub = subject,
            event_time = eventTime,
        };
        return CreateSignedToken(
            new
            {
                iss = AppleIssuer,
                aud = audience,
                iat = DateTimeOffset.UtcNow.ToUnixTimeSeconds(),
                jti = Guid.NewGuid().ToString(),
                events = eventsAsText ? JsonSerializer.Serialize(events) : (object)events,
            },
            signingKey ?? appleKey
        );
    }

    // The returned task completes when the failure was delivered
    public Task FailNextRevenueCatRequest()
    {
        var failure = new TaskCompletionSource();
        pendingRevenueCatFailure = failure;
        return failure.Task;
    }

    public async ValueTask InitializeAsync()
    {
        using var cancellationTokenSource = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        cancellationTokenSource.CancelAfter(TimeSpan.FromMinutes(5));
        var cancellationToken = cancellationTokenSource.Token;
        var appHost = await DistributedApplicationTestingBuilder.CreateAsync<Projects.Murmli_Backend_Aspire>(
            [
                "--Parameters:better-auth-secret=murmli-test-better-auth-secret-0123456789",
                "--Parameters:auth-service-key=murmli-test-auth-service-key",
                $"--Parameters:initial-admins=apple:{InitialAdminAppleSubject}, google:{InitialAdminGoogleSubject}",
                "--Parameters:revenuecat-api-key=murmli-test-revenuecat-key",
                "--Parameters:revenuecat-project-id=murmli-test-project",
                "--Parameters:revenuecat-webhook-authorization=murmli-test-webhook-authorization",
                "--Parameters:revenuecat-webhook-signing-secret=murmli-test-webhook-secret",
                $"--Parameters:sign-in-with-apple-key={AppleTokenServer.CreateKeyFileAsBase64()}",
                $"--Parameters:sign-in-with-apple-key-id={AppleTokenServer.KeyId}",
            ],
            cancellationToken
        );
        revenueCat.Urls.Add("http://127.0.0.1:0");
        revenueCat.Run(context =>
        {
            if (Interlocked.Exchange(ref pendingRevenueCatFailure, null) is { } failure)
            {
                context.Response.StatusCode = StatusCodes.Status500InternalServerError;
                failure.SetResult();
            }

            return Task.CompletedTask;
        });
        await revenueCat.StartAsync(cancellationToken);
        var appleTokenServerAddress = await AppleTokenServer.StartAsync(appHost.Configuration, cancellationToken);
        // The started API has the real AI provider and the real RevenueCat, no call may reach them
        appHost
            .CreateResourceBuilder(appHost.Resources.OfType<ProjectResource>().Single(resource => resource.Name == "api"))
            .WithEnvironment("ItemRefinement__Enabled", "false")
            .WithEnvironment("RevenueCat__BaseAddress", $"{revenueCat.Urls.Single()}/v2/");
        appHost
            .CreateResourceBuilder(appHost.Resources.OfType<NodeAppResource>().Single(resource => resource.Name == "auth"))
            .WithEnvironment(
                "NODE_OPTIONS",
                $"--import={new Uri(Path.Combine(AppContext.BaseDirectory, "Infrastructure", "apple-keys.mjs")).AbsoluteUri}"
            )
            .WithEnvironment("APPLE_KEYS", CreateAppleKeys())
            .WithEnvironment("APPLE_TOKEN_SERVER", appleTokenServerAddress);
        App = await appHost.BuildAsync(cancellationToken);
        await App.StartAsync(cancellationToken);
        await App.ResourceNotifications.WaitForResourceHealthyAsync("api", cancellationToken);
        await App.ResourceNotifications.WaitForResourceHealthyAsync("auth", cancellationToken);
        await App.ResourceNotifications.WaitForResourceHealthyAsync("website", cancellationToken);
        await App.ResourceNotifications.WaitForResourceHealthyAsync("admin", cancellationToken);
    }

    public async ValueTask DisposeAsync()
    {
        // xUnit also disposes a fixture whose InitializeAsync failed before the app was built
        if (App is not null)
        {
            await App.DisposeAsync();
        }

        await revenueCat.DisposeAsync();
        await AppleTokenServer.DisposeAsync();
        appleKey.Dispose();
    }

    private static string CreateSignedToken<TPayload>(TPayload payload, RSA signingKey)
    {
        var content = $"{Encode(new { alg = "RS256", kid = AppleKeyId })}.{Encode(payload)}";
        var signature = signingKey.SignData(Encoding.ASCII.GetBytes(content), HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        return $"{content}.{Base64Url.EncodeToString(signature)}";

        static string Encode<T>(T value) => Base64Url.EncodeToString(JsonSerializer.SerializeToUtf8Bytes(value));
    }

    private string CreateAppleKeys()
    {
        var parameters = appleKey.ExportParameters(includePrivateParameters: false);
        return JsonSerializer.Serialize(
            new
            {
                keys = new[]
                {
                    new
                    {
                        kty = "RSA",
                        kid = AppleKeyId,
                        use = "sig",
                        alg = "RS256",
                        n = Base64Url.EncodeToString(parameters.Modulus),
                        e = Base64Url.EncodeToString(parameters.Exponent),
                    },
                },
            }
        );
    }
}
