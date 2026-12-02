using Azure.Core;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Murmli.Backend.Data.Extensions;
using Npgsql;

namespace Murmli.Backend.Data.Tests.Extensions;

public class HostApplicationBuilderExtensionsTests
{
    // A password keeps Aspire from requesting an Entra token
    private const string ConnectionStringWithPassword = "Host=localhost;Database=murmli;Username=postgres;Password=postgres";

    [Theory]
    [InlineData("true", true)]
    [InlineData("false", false)]
    [InlineData(null, false)]
    public void AddMurmliDbContext_SensitiveDataSwitch_ConfiguresSensitiveDataLogging(string? recordSensitiveData, bool expectedEnabled)
    {
        var builder = CreateBuilder(recordSensitiveData);

        builder.AddMurmliDbContext();
        using var host = builder.Build();
        using var scope = host.Services.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();

        Assert.Equal(
            expectedEnabled,
            context.GetService<IDbContextOptions>().FindExtension<CoreOptionsExtension>()!.IsSensitiveDataLoggingEnabled
        );
    }

    [Fact]
    public void AddMurmliDbContext_ConnectionStringConfigured_KeepsConfigureNpgsqlOptions()
    {
        var builder = CreateBuilder();

        builder.AddMurmliDbContext(
            settings => settings.DisableRetry = true,
            (_, npgsql) => npgsql.EnableRetryOnFailure(),
            (_, connection) => connection.MaxPoolSize = 20
        );
        using var host = builder.Build();
        using var scope = host.Services.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();

        Assert.Equal(
            (true, 20),
            (
                context.Database.CreateExecutionStrategy().RetriesOnFailure,
                new NpgsqlConnectionStringBuilder(context.Database.GetDbConnection().ConnectionString).MaxPoolSize
            )
        );
    }

    [Fact]
    public void AddMurmliDbContext_ConnectionStringWithoutPassword_KeepsEntraAuthentication()
    {
        // Npgsql caches data sources per connection string across hosts, no other test may use this one
        var builder = CreateBuilder(connectionString: "Host=localhost;Database=entra_authentication");
        var credential = new RecordingTokenCredential();

        builder.AddMurmliDbContext(
            settings => settings.Credential = credential,
            (_, npgsql) => npgsql.EnableRetryOnFailure(),
            (_, connection) => connection.MaxPoolSize = 20
        );
        using var host = builder.Build();
        using var scope = host.Services.CreateScope();
        scope.ServiceProvider.GetRequiredService<MurmliDbContext>().Database.GetDbConnection();

        Assert.True(credential.TokenRequested);
    }

    private static HostApplicationBuilder CreateBuilder(
        string? recordSensitiveData = null,
        string connectionString = ConnectionStringWithPassword
    )
    {
        var builder = Host.CreateApplicationBuilder(
            new HostApplicationBuilderSettings { EnvironmentName = Environments.Production }
        );
        builder.Configuration.AddInMemoryCollection(
            new Dictionary<string, string?>
            {
                ["ConnectionStrings:murmli"] = connectionString,
                ["Telemetry:RecordSensitiveData"] = recordSensitiveData,
            }
        );
        return builder;
    }

    private sealed class RecordingTokenCredential : TokenCredential
    {
        public bool TokenRequested { get; private set; }

        public override AccessToken GetToken(TokenRequestContext requestContext, CancellationToken cancellationToken)
        {
            TokenRequested = true;
            return new AccessToken("token", DateTimeOffset.UtcNow.AddHours(1));
        }

        public override ValueTask<AccessToken> GetTokenAsync(TokenRequestContext requestContext, CancellationToken cancellationToken) =>
            ValueTask.FromResult(GetToken(requestContext, cancellationToken));
    }
}
