using System.Text.Json;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed record AccountSettingsCatalogFile(IReadOnlyList<string> Languages)
{
    private static readonly JsonSerializerOptions SerializerOptions = new(JsonSerializerOptions.Strict)
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
    };

    public static async Task<AccountSettingsCatalogFile> ReadAsync()
    {
        await using var stream = File.OpenRead(Path.Combine(AppContext.BaseDirectory, "Fixtures", "SyncCases", "account", "settings.json"));
        return Assert.IsType<AccountSettingsCatalogFile>(
            await JsonSerializer.DeserializeAsync<AccountSettingsCatalogFile>(stream, SerializerOptions, TestContext.Current.CancellationToken)
        );
    }
}
