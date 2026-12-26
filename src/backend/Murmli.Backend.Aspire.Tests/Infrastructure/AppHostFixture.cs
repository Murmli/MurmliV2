using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Microsoft.AspNetCore.Builder;

namespace Murmli.Backend.Aspire.Tests.Infrastructure;

public sealed class AppHostFixture : IAsyncLifetime
{
    // Stands in for RevenueCat, which the API asks to delete the customer of a deleted account
    private readonly WebApplication revenueCat = WebApplication.CreateSlimBuilder().Build();

    public DistributedApplication App { get; private set; } = null!;

    public async ValueTask InitializeAsync()
    {
        using var cancellationTokenSource = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
        cancellationTokenSource.CancelAfter(TimeSpan.FromMinutes(5));
        var cancellationToken = cancellationTokenSource.Token;
        var appHost = await DistributedApplicationTestingBuilder.CreateAsync<Projects.Murmli_Backend_Aspire>(
            [
                "--Parameters:better-auth-secret=murmli-test-better-auth-secret-0123456789",
                "--Parameters:auth-service-key=murmli-test-auth-service-key",
                "--Parameters:anthropic-api-keys=murmli-test-api-key",
                "--Parameters:anthropic-model=murmli-test-model",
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
    }
}
