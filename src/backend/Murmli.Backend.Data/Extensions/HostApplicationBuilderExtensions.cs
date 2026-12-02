using Aspire.Azure.Npgsql.EntityFrameworkCore.PostgreSQL;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Murmli.Backend.Telemetry.Extensions;
using Npgsql;
using Npgsql.EntityFrameworkCore.PostgreSQL.Infrastructure;

namespace Murmli.Backend.Data.Extensions;

public static class HostApplicationBuilderExtensions
{
    public static void AddMurmliDbContext(
        this IHostApplicationBuilder builder,
        Action<AzureNpgsqlEntityFrameworkCorePostgreSQLSettings>? configureSettings = null,
        Action<IServiceProvider, NpgsqlDbContextOptionsBuilder>? configureNpgsql = null,
        Action<IServiceProvider, NpgsqlConnectionStringBuilder>? configureConnectionString = null
    )
    {
        builder.AddAzureNpgsqlDbContext<MurmliDbContext>(
            "murmli",
            configureSettings,
            configureDbContextOptions: options => options.EnableSensitiveDataLogging(builder.Configuration.RecordsSensitiveData())
        );
        if (configureNpgsql is not null || configureConnectionString is not null)
        {
            // Registered after Aspire's options, so a retry strategy configured here replaces Aspire's default
            // UseNpgsql with a connection string keeps Aspire's Entra ID data source action, ConfigureDataSource would replace it
            builder.Services.ConfigureDbContext<MurmliDbContext>(
                (services, options) =>
                {
                    var connection = new NpgsqlConnectionStringBuilder(RelationalOptionsExtension.Extract(options.Options).ConnectionString);
                    configureConnectionString?.Invoke(services, connection);
                    options.UseNpgsql(connection.ConnectionString, npgsql => configureNpgsql?.Invoke(services, npgsql));
                }
            );
        }
    }
}
