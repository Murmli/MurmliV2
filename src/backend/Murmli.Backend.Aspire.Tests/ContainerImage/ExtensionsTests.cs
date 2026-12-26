#pragma warning disable ASPIREPIPELINES003

using Aspire.Hosting.ApplicationModel;
using Murmli.Backend.Aspire.Tests.Infrastructure;

namespace Murmli.Backend.Aspire.Tests.ContainerImage;

public class ExtensionsTests
{
    [Theory]
    [InlineData("admin")]
    [InlineData("api")]
    [InlineData("auth")]
    [InlineData("product-import")]
    [InlineData("website")]
    public async Task WithContainerImageTag_TagConfigured_TagsPushedImage(string resourceName)
    {
        await using var appHost = await AppHostEnvironment.CreatePublishModeAppHostAsync(["--ContainerImage:Tag=412-c631ea7"]);
        var resource = appHost.Resources.Single(resource => resource.Name == resourceName);
        var options = new ContainerImagePushOptions { RemoteImageName = resourceName, RemoteImageTag = "latest" };

        await InvokePushOptionsCallbacksAsync(resource, options);

        Assert.Equal("412-c631ea7", options.RemoteImageTag);
    }

    [Theory]
    [InlineData("admin")]
    [InlineData("api")]
    [InlineData("auth")]
    [InlineData("product-import")]
    [InlineData("website")]
    public async Task WithContainerImageTag_NoTagConfigured_KeepsAspireDefaultTag(string resourceName)
    {
        await using var appHost = await AppHostEnvironment.CreatePublishModeAppHostAsync([]);
        var resource = appHost.Resources.Single(resource => resource.Name == resourceName);

        Assert.Empty(resource.Annotations.OfType<ContainerImagePushOptionsCallbackAnnotation>());
    }

    private static async Task InvokePushOptionsCallbacksAsync(IResource resource, ContainerImagePushOptions options)
    {
        var context = new ContainerImagePushOptionsCallbackContext
        {
            Resource = resource,
            CancellationToken = TestContext.Current.CancellationToken,
            Options = options,
        };

        foreach (var annotation in resource.Annotations.OfType<ContainerImagePushOptionsCallbackAnnotation>())
        {
            await annotation.Callback(context);
        }
    }
}
