using System.Xml.Linq;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.DataProtection.KeyManagement;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.DataProtection;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.KeyRing;

public class KeyRingRepositoryTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task Start_EmptyDatabase_StoresTheRingKeyOnlyEncrypted()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        var ringKey = Assert.Single(await ReadRingKeysAsync(api));
        Assert.Contains("EncryptedData", ringKey);
        Assert.DoesNotContain("masterKey", ringKey);
    }

    [Fact]
    public async Task Start_SameCertificate_ReadsWhatAnotherInstanceProtected()
    {
        await using var firstApi = await ApiHost.StartAsync(connectionString);
        await using var secondApi = await ApiHost.StartAsync(connectionString);

        Assert.Equal("protected-text", CreateProtector(secondApi).Unprotect(CreateProtector(firstApi).Protect("protected-text")));
    }

    [Fact]
    public async Task Start_AnotherCertificate_StartsAndAddsARingKey()
    {
        await using (await ApiHost.StartAsync(connectionString)) { }

        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["DataProtection:Certificate"] = TestCertificates.CreateWithRsaKey() }
        );

        Assert.Equal(2, (await ReadRingKeysAsync(api)).Count);
        var protector = CreateProtector(api);
        Assert.Equal("protected-text", protector.Unprotect(protector.Protect("protected-text")));
    }

    [Fact]
    public async Task Start_AnswerOfTheRingInsertLost_KeepsOneLoadableRingKey()
    {
        var interruption = new InterruptedRingInsert();
        var logRecords = new List<LogRecord>();
        await using (await ApiHost.StartAsync(connectionString, logRecords: logRecords, interceptor: interruption)) { }

        await using var api = await ApiHost.StartAsync(connectionString);

        Assert.False(interruption.LosesNextAnswer);
        // A failure while loading the ring at start is only logged
        Assert.DoesNotContain(
            logRecords,
            record => record.Exception is not null && record.CategoryName!.StartsWith("Microsoft.AspNetCore.DataProtection", StringComparison.Ordinal)
        );
        Assert.Single(await ReadRingKeysAsync(api));
    }

    [Fact]
    public async Task StoreElement_DatabaseRefusesTheKey_Throws()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var repository = api.Services.GetRequiredService<IOptions<KeyManagementOptions>>().Value.XmlRepository!;

        // Postgres refuses U+0000 in text
        Assert.Throws<DbUpdateException>(() => repository.StoreElement(new XElement("key"), "\0"));
    }

    private static IDataProtector CreateProtector(ApiHost api) =>
        api.Services.GetRequiredService<IDataProtectionProvider>().CreateProtector("Murmli.Test");

    private static Task<List<string>> ReadRingKeysAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context.Set<DataProtectionKey>().Select(key => key.Xml).ToListAsync(TestContext.Current.CancellationToken)
        );
}
