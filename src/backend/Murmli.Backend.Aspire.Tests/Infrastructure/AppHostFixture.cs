using System.Buffers.Text;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.JavaScript;
using Microsoft.AspNetCore.Builder;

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

    public DistributedApplication App { get; private set; } = null!;

    public string CreateAppleToken(string audience, string subject)
    {
        var issuedAt = DateTimeOffset.UtcNow;
        return SignAsApple(
            new
            {
                iss = AppleIssuer,
                aud = audience,
                sub = subject,
                iat = issuedAt.ToUnixTimeSeconds(),
                exp = issuedAt.AddMinutes(10).ToUnixTimeSeconds(),
            }
        );
    }

    public string CreateAppleNotification(
        string audience,
        string type,
        string subject,
        DateTimeOffset eventTime,
        bool hasEventsAsText = false
    )
    {
        var events = new
        {
            type,
            sub = subject,
            event_time = eventTime.ToUnixTimeSeconds(),
        };
        return SignAsApple(
            new
            {
                iss = AppleIssuer,
                aud = audience,
                iat = DateTimeOffset.UtcNow.ToUnixTimeSeconds(),
                jti = Guid.NewGuid().ToString(),
                events = hasEventsAsText ? JsonSerializer.Serialize(events) : (object)events,
            }
        );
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
            ],
            cancellationToken
        );
        revenueCat.Urls.Add("http://127.0.0.1:0");
        revenueCat.Run(_ => Task.CompletedTask);
        await revenueCat.StartAsync(cancellationToken);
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
            .WithEnvironment("APPLE_KEYS", CreateAppleKeys());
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
        appleKey.Dispose();
    }

    private string SignAsApple<T>(T claims)
    {
        var header = Encode(new { alg = "RS256", kid = AppleKeyId });
        var payload = Encode(claims);
        var signature = appleKey.SignData(Encoding.ASCII.GetBytes($"{header}.{payload}"), HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
        return $"{header}.{payload}.{Base64Url.EncodeToString(signature)}";

        static string Encode<TValue>(TValue value) => Base64Url.EncodeToString(JsonSerializer.SerializeToUtf8Bytes(value));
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
