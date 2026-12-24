using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Data;
using Npgsql;
using Testcontainers.PostgreSql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

public sealed class PostgresFixture : IAsyncLifetime
{
    private readonly PostgreSqlContainer container = new PostgreSqlBuilder("postgres:18")
        .WithCommand("-c", "max_connections=300")
        .Build();

    public string CreateDatabaseConnectionString() => CreateConnectionString($"test_{Guid.NewGuid():N}");

    public async ValueTask InitializeAsync()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await container.StartAsync(cancellationToken);
        // PostgreSQL copies template1 into every new database, so only the first migration of a container costs time
        // A pooled connection would stay open, and CREATE DATABASE fails while the template is in use
        await using var context = new MurmliDbContext(
            new DbContextOptionsBuilder<MurmliDbContext>().UseNpgsql(CreateConnectionString("template1", pooling: false)).Options
        );
        await context.Database.MigrateAsync(cancellationToken);
    }

    public ValueTask DisposeAsync() => container.DisposeAsync();

    private string CreateConnectionString(string database, bool pooling = true) =>
        new NpgsqlConnectionStringBuilder(container.GetConnectionString()) { Database = database, Pooling = pooling }.ConnectionString;
}
