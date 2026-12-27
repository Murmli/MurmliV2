using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests.Api;

public class ExtensionsTests
{
    [Fact]
    public async Task AddApi_OpenApiEnabled_PassesSwitchToApi()
    {
        var environment = await AppHostEnvironment.GetAsync("api", ["--OpenApi:Enabled=true"]);

        Assert.Equal("true", environment["OpenApi__Enabled"]);
    }

    [Fact]
    public async Task AddApi_OpenApiDisabled_PassesNoSwitch()
    {
        var environment = await AppHostEnvironment.GetAsync("api", ["--OpenApi:Enabled=false"]);

        Assert.DoesNotContain("OpenApi__Enabled", environment.Keys);
    }

    [Fact]
    public async Task AddApi_DatabaseMaxPoolSizeConfigured_PassesItToTheApi()
    {
        var environment = await AppHostEnvironment.GetAsync("api", ["--Database:MaxPoolSize=20"]);

        Assert.Equal("20", environment["Database__MaxPoolSize"]);
    }

    [Fact]
    public async Task AddApi_DatabaseMaxPoolSizeMissing_PassesNoPoolSize()
    {
        var environment = await AppHostEnvironment.GetAsync("api", []);

        Assert.DoesNotContain("Database__MaxPoolSize", environment.Keys);
    }

    [Fact]
    public async Task AddApi_LiveSettingsConfigured_PassesThemToTheApi()
    {
        var environment = await AppHostEnvironment.GetAsync(
            "api",
            ["--Sync:Live:MaxConnectionsPerAccount=7", "--Sync:Live:ShutdownReconnectWindowSeconds=90"]
        );

        Assert.Equal(("7", "90"), (environment["Sync__Live__MaxConnectionsPerAccount"], environment["Sync__Live__ShutdownReconnectWindowSeconds"]));
    }

    [Fact]
    public async Task AddApi_LiveSettingsMissing_PassesNoLiveSettings()
    {
        var environment = await AppHostEnvironment.GetAsync(
            "api",
            ["--Sync:Live:MaxConnectionsPerAccount=", "--Sync:Live:ShutdownReconnectWindowSeconds="]
        );

        Assert.DoesNotContain(environment.Keys, key => key.StartsWith("Sync__Live__", StringComparison.Ordinal));
    }

    [Fact]
    public async Task AddApi_InvitationLinkBaseAddressSet_PassesItToApi()
    {
        var environment = await AppHostEnvironment.GetAsync("api", ["--Sharing:InvitationLinkBaseAddress=https://invite.example"]);

        Assert.Equal("https://invite.example", environment["Sharing__InvitationLinkBaseAddress"]);
    }

    [Fact]
    public async Task AddApi_InvitationLinkBaseAddressMissing_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() =>
            AppHostEnvironment.GetAsync("api", ["--Sharing:InvitationLinkBaseAddress="])
        );

        Assert.Contains("Sharing:InvitationLinkBaseAddress", exception.Message);
    }

    [Fact]
    public async Task AddApi_DataProtectionCertificateSet_PassesParameterReferenceInsteadOfValue()
    {
        var environment = await AppHostEnvironment.GetAsync(
            "api",
            [.. AppHostEnvironment.PublishModeArguments, "--Parameters:data-protection-certificate=plain-text-certificate"]
        );

        Assert.Equal("{data-protection-certificate.value}", environment["DataProtection__Certificate"]);
    }

    [Fact]
    public async Task AddApi_DataProtectionCertificateMissing_HasNoGeneratedValue()
    {
        await using var appHost = await AppHostEnvironment.CreatePublishModeAppHostAsync([]);

        var parameter = appHost.Resources.OfType<ParameterResource>().Single(parameter => parameter.Name == "data-protection-certificate");
        await Assert.ThrowsAsync<MissingParameterValueException>(async () =>
            await parameter.GetValueAsync(TestContext.Current.CancellationToken)
        );
    }

    [Fact]
    public async Task AddApi_BillingDefaultsSet_PassesParameterReferenceInsteadOfValue()
    {
        var environment = await AppHostEnvironment.GetAsync("api", ["""--Parameters:billing-defaults={"StartingCredits":4711}"""]);

        Assert.Equal("{billing-defaults.value}", environment["Billing__Defaults"]);
    }

    [Fact]
    public async Task AddApi_RevenueCatParametersSet_PassesParameterReferencesInsteadOfValues()
    {
        var environment = await AppHostEnvironment.GetAsync(
            "api",
            [
                "--Parameters:revenuecat-api-key=plain-text-key",
                "--Parameters:revenuecat-project-id=plain-text-project",
                "--Parameters:revenuecat-webhook-authorization=plain-text-authorization",
                "--Parameters:revenuecat-webhook-signing-secret=plain-text-secret",
            ]
        );

        Assert.Equal(
            [
                "{revenuecat-api-key.value}",
                "{revenuecat-project-id.value}",
                "{revenuecat-webhook-authorization.value}",
                "{revenuecat-webhook-signing-secret.value}",
            ],
            [
                environment["RevenueCat__ApiKey"],
                environment["RevenueCat__ProjectId"],
                environment["RevenueCat__WebhookAuthorization"],
                environment["RevenueCat__WebhookSigningSecret"],
            ]
        );
    }

    [Fact]
    public async Task AddApi_AnthropicParametersSet_PassesParameterReferencesInsteadOfValues()
    {
        var environment = await AppHostEnvironment.GetAsync(
            "api",
            ["--Parameters:anthropic-api-keys=plain-text-key-1,plain-text-key-2", "--Parameters:anthropic-model=plain-text-model"]
        );

        Assert.Equal(
            ("{anthropic-api-keys.value}", "{anthropic-model.value}"),
            (environment["Anthropic__ApiKeys"], environment["Anthropic__Model"])
        );
    }

    [Theory]
    [InlineData]
    [InlineData("--Parameters:anthropic-api-keys=")]
    public async Task AddApi_AnthropicApiKeysMissing_PassesNone(params string[] arguments) =>
        Assert.Equal("none", await GetParameterValueAsync("anthropic-api-keys", arguments));

    [Theory]
    [InlineData]
    [InlineData("--Parameters:anthropic-model=")]
    public async Task AddApi_AnthropicModelMissing_PassesNone(params string[] arguments) =>
        Assert.Equal("none", await GetParameterValueAsync("anthropic-model", arguments));

    // Environment variables cannot contain the hyphens of the name
    [Fact]
    public async Task AddApi_AnthropicApiKeysWithUnderscores_PassesThem() =>
        Assert.Equal("plain-text-key", await GetParameterValueAsync("anthropic-api-keys", ["--Parameters:anthropic_api_keys=plain-text-key"]));

    private static async Task<string?> GetParameterValueAsync(string name, string[] arguments)
    {
        await using var appHost = await AppHostEnvironment.CreatePublishModeAppHostAsync(arguments);
        var parameter = appHost.Resources.OfType<ParameterResource>().Single(parameter => parameter.Name == name);
        return await parameter.GetValueAsync(TestContext.Current.CancellationToken);
    }
}
