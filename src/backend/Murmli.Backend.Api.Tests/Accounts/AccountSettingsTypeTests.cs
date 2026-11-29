using System.Net;
using System.Text.Json.Nodes;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Accounts;

public class AccountSettingsTypeTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private const string DataTypeName = "accountSettings";

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Sync_EveryLanguageOfTheCatalog_RoundTripsWithSendErrorReports(bool sendErrorReports)
    {
        foreach (var language in (await AccountSettingsCatalogFile.ReadAsync()).Languages)
        {
            var device = await SyncTestDevice.SignInAsync(fixture.Api);
            var create = CreateSettings(device, new JsonObject { ["language"] = language, ["sendErrorReports"] = sendErrorReports });

            var response = await SyncSettingsAsync(device, create);
            var readBack = await SyncSettingsAsync(device.OtherDevice());

            Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(create), "applied"), Assert.Single(response.Results));
            var record = Assert.Single(Assert.Single(readBack.Scopes).Records);
            Assert.Equal(
                (DataTypeName, device.PersonalScopeId, $$"""{"language":"{{language}}","sendErrorReports":{{(sendErrorReports ? "true" : "false")}}}"""),
                (record.DataType, record.Id, record.Fields.GetRawText())
            );
        }
    }

    [Theory]
    [InlineData("language", "\"german\"", """{"language":"german","sendErrorReports":null}""")]
    [InlineData("sendErrorReports", "false", """{"language":null,"sendErrorReports":false}""")]
    public async Task Sync_CreateWithOneSetting_LeavesOtherSettingNull(string field, string valueJson, string expectedFieldsJson)
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);

        await SyncSettingsAsync(device, CreateSettings(device, new JsonObject { [field] = JsonNode.Parse(valueJson) }));

        var record = Assert.Single(Assert.Single((await SyncSettingsAsync(device.OtherDevice())).Scopes).Records);
        Assert.Equal(expectedFieldsJson, record.Fields.GetRawText());
    }

    [Theory]
    [InlineData("unknownLanguage")]
    [InlineData("languageAsNumber")]
    [InlineData("sendErrorReportsAsString")]
    [InlineData("delete")]
    [InlineData("otherRecordId")]
    public async Task Sync_InvalidSettingsCommand_RejectedInvalidAndKeepsSettings(string scenario)
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        var now = fixture.Api.TimeProvider.GetUtcNow();
        await SyncSettingsAsync(
            device,
            device.CreateCommand(
                "create",
                DataTypeName,
                device.PersonalScopeId,
                device.PersonalScopeId,
                now.AddSeconds(-10),
                new JsonObject { ["language"] = "german", ["sendErrorReports"] = true }
            )
        );
        var command = scenario switch
        {
            "unknownLanguage" => SetFields(new JsonObject { ["language"] = "french" }),
            "languageAsNumber" => SetFields(new JsonObject { ["language"] = 5 }),
            "sendErrorReportsAsString" => SetFields(new JsonObject { ["sendErrorReports"] = "false" }),
            "delete" => device.CreateCommand("delete", DataTypeName, device.PersonalScopeId, device.PersonalScopeId, now, null),
            "otherRecordId" => device.CreateCommand(
                "create",
                DataTypeName,
                device.PersonalScopeId,
                Guid.NewGuid(),
                now,
                new JsonObject { ["language"] = "english" }
            ),
            _ => throw new ArgumentOutOfRangeException(nameof(scenario), scenario, null),
        };

        var response = await SyncSettingsAsync(device, command);

        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(command), "rejected", "invalid"), Assert.Single(response.Results));
        var settings = Assert.IsType<AccountSettings>(await ReadSettingsAsync(device.PersonalScopeId));
        Assert.Equal(("german", (bool?)true), (settings.Language, settings.SendErrorReports));

        JsonObject SetFields(JsonObject fields) =>
            device.CreateCommand("setFields", DataTypeName, device.PersonalScopeId, device.PersonalScopeId, now, fields);
    }

    [Fact]
    public async Task DeleteMe_WithSettings_LeavesNoSettings()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        var create = CreateSettings(device, new JsonObject { ["language"] = "english", ["sendErrorReports"] = false });
        var setup = await SyncSettingsAsync(device, create);
        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(create), "applied"), Assert.Single(setup.Results));

        var statusCode = await fixture.Api.DeleteMeAsync(device.AuthUserId);

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Null(await ReadSettingsAsync(device.PersonalScopeId));
    }

    private JsonObject CreateSettings(SyncTestDevice device, JsonObject fields) =>
        device.CreateCommand("create", DataTypeName, device.PersonalScopeId, device.PersonalScopeId, fixture.Api.TimeProvider.GetUtcNow(), fields);

    private static Task<SyncResponse> SyncSettingsAsync(SyncTestDevice device, params JsonObject[] commands) =>
        device.SyncAsync([DataTypeName], commands);

    private Task<AccountSettings?> ReadSettingsAsync(Guid personalScopeId) =>
        fixture.Api.QueryDatabaseAsync(context =>
            context
                .Set<AccountSettings>()
                .AsNoTracking()
                .SingleOrDefaultAsync(settings => settings.Id == personalScopeId, TestContext.Current.CancellationToken)
        );
}
