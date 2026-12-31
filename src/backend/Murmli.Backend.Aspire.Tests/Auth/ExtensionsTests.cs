using Aspire.Hosting.JavaScript;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests.Auth;

public class ExtensionsTests
{
    [Fact]
    public async Task AddAuth_PublishMode_PassesDatabaseUserAndNoSeedUser()
    {
        var environment = await AppHostEnvironment.GetAsync("auth", AppHostEnvironment.PublishModeArguments);

        Assert.Equal("{backend-identity.outputs.principalName}", environment["PGUSER"]);
        Assert.DoesNotContain("SEED_USER_ID", environment.Keys);
        Assert.DoesNotContain("SEED_USER_EMAIL", environment.Keys);
        Assert.DoesNotContain("SEED_USER_PASSWORD", environment.Keys);
    }

    [Fact]
    public async Task AddAuth_RunMode_PassesSeedUserAndNoDatabaseUser()
    {
        var environment = await AppHostEnvironment.GetAsync("auth", []);

        Assert.Equal("local-test-user", environment["SEED_USER_ID"]);
        Assert.Equal("test@murmli.de", environment["SEED_USER_EMAIL"]);
        Assert.Equal("password", environment["SEED_USER_PASSWORD"]);
        Assert.DoesNotContain("PGUSER", environment.Keys);
    }

    [Fact]
    public async Task AddAuth_PublishMode_InstallsWithoutDevDependencies()
    {
        var arguments = await GetInstallArgumentsAsync(AppHostEnvironment.PublishModeArguments);

        Assert.Contains("--omit=dev", arguments);
    }

    [Fact]
    public async Task AddAuth_RunMode_InstallsDevDependencies()
    {
        var arguments = await GetInstallArgumentsAsync([]);

        Assert.DoesNotContain("--omit=dev", arguments);
    }

    [Fact]
    public async Task AddAuth_SecretsSet_PassesParameterReferencesInsteadOfValues()
    {
        string[] arguments = ["--Parameters:better-auth-secret=plain-text-secret", "--Parameters:auth-service-key=plain-text-key"];

        var authEnvironment = await AppHostEnvironment.GetAsync("auth", arguments);
        var apiEnvironment = await AppHostEnvironment.GetAsync("api", arguments);

        Assert.Equal("{better-auth-secret.value}", authEnvironment["BETTER_AUTH_SECRET"]);
        Assert.Equal("{auth-service-key.value}", authEnvironment["AUTH_SERVICE_KEY"]);
        Assert.Equal("{auth-service-key.value}", apiEnvironment["AuthService__Key"]);
    }

    [Fact]
    public async Task AddAuth_InitialAdminsSet_PassesParameterReferenceInsteadOfValue()
    {
        const string argument = "--Parameters:initial-admins=apple:plain-text-id";

        var runModeEnvironment = await AppHostEnvironment.GetAsync("auth", [argument]);
        var publishModeEnvironment = await AppHostEnvironment.GetAsync("auth", [.. AppHostEnvironment.PublishModeArguments, argument]);

        Assert.Equal(
            ("{initial-admins.value}", "{initial-admins.value}"),
            (runModeEnvironment["INITIAL_ADMINS"], publishModeEnvironment["INITIAL_ADMINS"])
        );
    }

    [Theory]
    [InlineData]
    [InlineData("--Parameters:initial-admins=")]
    public async Task AddAuth_InitialAdminsMissing_PassesNone(params string[] arguments)
    {
        var runModeValue = await AppHostEnvironment.GetParameterValueAsync("initial-admins", arguments);
        var publishModeValue = await AppHostEnvironment.GetParameterValueAsync(
            "initial-admins",
            [.. AppHostEnvironment.PublishModeArguments, .. arguments]
        );

        Assert.Equal(("none", "none"), (runModeValue, publishModeValue));
    }

    [Fact]
    public async Task AddAuth_SignInWithAppleKeySet_PassesParameterReferencesInsteadOfValues()
    {
        var environment = await AppHostEnvironment.GetAsync(
            "auth",
            [
                .. AppHostEnvironment.PublishModeArguments,
                "--Parameters:sign-in-with-apple-key=plain-text-key",
                "--Parameters:sign-in-with-apple-key-id=plain-text-key-id",
            ]
        );

        Assert.Equal(
            ("{sign-in-with-apple-key.value}", "{sign-in-with-apple-key-id.value}"),
            (environment["SIGN_IN_WITH_APPLE_KEY"], environment["SIGN_IN_WITH_APPLE_KEY_ID"])
        );
    }

    [Theory]
    [InlineData("sign-in-with-apple-key")]
    [InlineData("sign-in-with-apple-key", "--Parameters:sign-in-with-apple-key=")]
    [InlineData("sign-in-with-apple-key-id")]
    [InlineData("sign-in-with-apple-key-id", "--Parameters:sign-in-with-apple-key-id=")]
    public async Task AddAuth_SignInWithAppleKeyMissing_PassesNone(string parameterName, params string[] arguments) =>
        Assert.Equal("none", await AppHostEnvironment.GetParameterValueAsync(parameterName, arguments));

    [Fact]
    public async Task AddAuth_AppleTeamIdSet_PassesItToAuth()
    {
        var environment = await AppHostEnvironment.GetAsync("auth", ["--Apple:TeamId=TEAM123456"]);

        Assert.Equal("TEAM123456", environment["APPLE_TEAM_ID"]);
    }

    [Fact]
    public async Task AddAuth_AppleBundleIdentifierSet_PassesItToAuth()
    {
        var environment = await AppHostEnvironment.GetAsync("auth", ["--Apple:BundleIdentifier=de.example.app"]);

        Assert.Equal("de.example.app", environment["APPLE_BUNDLE_IDENTIFIER"]);
    }

    [Fact]
    public async Task AddAuth_AppleBundleIdentifierEmpty_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => AppHostEnvironment.GetAsync("auth", ["--Apple:BundleIdentifier="]));

        Assert.Contains("Apple:BundleIdentifier", exception.Message);
    }

    [Fact]
    public async Task AddAuth_AppleServicesIdSet_PassesItToAuth()
    {
        var environment = await AppHostEnvironment.GetAsync("auth", ["--Apple:ServicesId=de.example.admin"]);

        Assert.Equal("de.example.admin", environment["APPLE_SERVICES_ID"]);
    }

    [Fact]
    public async Task AddAuth_AppleServicesIdEmpty_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => AppHostEnvironment.GetAsync("auth", ["--Apple:ServicesId="]));

        Assert.Contains("Apple:ServicesId", exception.Message);
    }

    [Fact]
    public async Task AddAuth_GoogleWebClientIdSet_PassesItToAuth()
    {
        var environment = await AppHostEnvironment.GetAsync("auth", ["--Google:WebClientId=web-client-id.apps.googleusercontent.com"]);

        Assert.Equal("web-client-id.apps.googleusercontent.com", environment["GOOGLE_WEB_CLIENT_ID"]);
    }

    [Fact]
    public async Task AddAuth_GoogleWebClientIdEmpty_Throws()
    {
        var exception = await Assert.ThrowsAsync<InvalidOperationException>(() => AppHostEnvironment.GetAsync("auth", ["--Google:WebClientId="]));

        Assert.Contains("Google:WebClientId", exception.Message);
    }

    [Fact]
    public async Task WithAuth_RunMode_PointsApiAtAuthService()
    {
        var authEnvironment = await AppHostEnvironment.GetAsync("auth", []);
        var apiEnvironment = await AppHostEnvironment.GetAsync("api", []);

        Assert.Equal(
            "{auth.bindings.http.url}/.well-known/openid-configuration",
            apiEnvironment["Authentication__Schemes__Bearer__MetadataAddress"]
        );
        Assert.Equal("{auth.bindings.http.url}", apiEnvironment["Authentication__Schemes__Bearer__ValidIssuer"]);
        Assert.Equal("{auth.bindings.http.url}", apiEnvironment["AuthService__BaseAddress"]);
        Assert.Equal("false", apiEnvironment["Authentication__Schemes__Bearer__RequireHttpsMetadata"]);
        Assert.Equal(authEnvironment["BETTER_AUTH_URL"], apiEnvironment["Authentication__Schemes__Bearer__ValidIssuer"]);
        Assert.Equal(authEnvironment["JWT_AUDIENCE"], apiEnvironment["Authentication__Schemes__Bearer__ValidAudiences__0"]);
    }

    [Fact]
    public async Task WithAuth_RunMode_PassesIdOfSeedUserToApi()
    {
        var authEnvironment = await AppHostEnvironment.GetAsync("auth", []);
        var apiEnvironment = await AppHostEnvironment.GetAsync("api", []);

        Assert.Equal(authEnvironment["SEED_USER_ID"], apiEnvironment["Admin__LocalTestUserId"]);
    }

    [Fact]
    public async Task WithAuth_PublishMode_PassesNoLocalTestUserToApi()
    {
        var environment = await AppHostEnvironment.GetAsync("api", AppHostEnvironment.PublishModeArguments);

        Assert.DoesNotContain("Admin__LocalTestUserId", environment.Keys);
    }

    [Fact]
    public async Task WithAuth_PublishMode_RequiresHttpsMetadata()
    {
        var environment = await AppHostEnvironment.GetAsync("api", AppHostEnvironment.PublishModeArguments);

        Assert.DoesNotContain("Authentication__Schemes__Bearer__RequireHttpsMetadata", environment.Keys);
    }

    [Fact]
    public async Task WithAuth_PublishMode_PointsIssuerAtAuthCustomDomain()
    {
        var authEnvironment = await AppHostEnvironment.GetAsync("auth", AppHostEnvironment.PublishModeArguments);
        var apiEnvironment = await AppHostEnvironment.GetAsync("api", AppHostEnvironment.PublishModeArguments);

        Assert.Equal("https://{auth-custom-domain.value}", authEnvironment["BETTER_AUTH_URL"]);
        Assert.Equal(authEnvironment["BETTER_AUTH_URL"], apiEnvironment["Authentication__Schemes__Bearer__ValidIssuer"]);
        Assert.Equal(
            "https://{auth-custom-domain.value}/.well-known/openid-configuration",
            apiEnvironment["Authentication__Schemes__Bearer__MetadataAddress"]
        );
        Assert.Equal("{auth.bindings.http.url}", apiEnvironment["AuthService__BaseAddress"]);
    }

    private static async Task<string[]> GetInstallArgumentsAsync(string[] arguments)
    {
        await using var appHost = await DistributedApplicationTestingBuilder.CreateAsync<Projects.Murmli_Backend_Aspire>(
            arguments,
            TestContext.Current.CancellationToken
        );

        var auth = appHost.Resources.Single(resource => resource.Name == "auth");
        return auth.Annotations.OfType<JavaScriptInstallCommandAnnotation>().Last().Args;
    }
}
