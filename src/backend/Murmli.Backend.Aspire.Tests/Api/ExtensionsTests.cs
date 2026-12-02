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
}
