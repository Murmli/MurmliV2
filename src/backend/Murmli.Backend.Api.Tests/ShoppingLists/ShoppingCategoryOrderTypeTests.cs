using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.ShoppingLists;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.ShoppingLists;

public class ShoppingCategoryOrderTypeTests(SyncApiFixture fixture) : IClassFixture<SyncApiFixture>
{
    private const string DataTypeName = "shoppingCategoryOrder";

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Sync_OrderOfCatalogCategories_RoundTripsInOrder(bool everyCategory)
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        string[] categories = everyCategory ? [.. (await ShoppingCatalogFile.ReadAsync()).Categories.Reverse()] : [];
        var create = CreateOrder(device, fixture.Api.TimeProvider.GetUtcNow(), new JsonArray([.. categories.Select(category => JsonValue.Create(category))]));

        var response = await SyncOrderAsync(device, create);
        var readBack = await SyncOrderAsync(device.OtherDevice());

        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(create), "applied"), Assert.Single(response.Results));
        var record = Assert.Single(Assert.Single(readBack.Scopes).Records);
        Assert.Equal(
            (DataTypeName, device.PersonalScopeId, $$"""{"categories":{{JsonSerializer.Serialize(categories)}}}"""),
            (record.DataType, record.Id, record.Fields.GetRawText())
        );
    }

    [Theory]
    [InlineData("unknownCategory")]
    [InlineData("duplicateCategory")]
    [InlineData("categoriesMissing")]
    [InlineData("delete")]
    public async Task Sync_InvalidOrderCommand_RejectedInvalidAndKeepsOrder(string scenario)
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        var now = fixture.Api.TimeProvider.GetUtcNow();
        await SyncOrderAsync(device, CreateOrder(device, now.AddSeconds(-10), new JsonArray("dairy", "bakery")));
        var command = scenario switch
        {
            "unknownCategory" => CreateOrder(device, now, new JsonArray("dairy", "unknown")),
            "duplicateCategory" => CreateOrder(device, now, new JsonArray("dairy", "dairy")),
            "categoriesMissing" => device.CreateCommand("create", DataTypeName, device.PersonalScopeId, device.PersonalScopeId, now, new JsonObject()),
            "delete" => device.CreateCommand("delete", DataTypeName, device.PersonalScopeId, device.PersonalScopeId, now, null),
            _ => throw new ArgumentOutOfRangeException(nameof(scenario), scenario, null),
        };

        var response = await SyncOrderAsync(device, command);

        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(command), "rejected", "invalid"), Assert.Single(response.Results));
        Assert.Equal(new[] { "dairy", "bakery" }, await ReadCategoriesAsync(device.PersonalScopeId));
    }

    [Fact]
    public async Task DeleteMe_WithCategoryOrder_LeavesNoOrder()
    {
        var device = await SyncTestDevice.SignInAsync(fixture.Api);
        var create = CreateOrder(device, fixture.Api.TimeProvider.GetUtcNow(), new JsonArray("dairy"));
        var setup = await SyncOrderAsync(device, create);
        Assert.Equal(new SyncCommandResult(SyncTestCommands.GetId(create), "applied"), Assert.Single(setup.Results));

        var statusCode = await fixture.Api.DeleteMeAsync(device.AuthUserId);

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Null(await ReadCategoriesAsync(device.PersonalScopeId));
    }

    private static JsonObject CreateOrder(SyncTestDevice device, DateTimeOffset time, JsonArray categories) =>
        device.CreateCommand(
            "create",
            DataTypeName,
            device.PersonalScopeId,
            device.PersonalScopeId,
            time,
            new JsonObject { ["categories"] = categories }
        );

    private static Task<SyncResponse> SyncOrderAsync(SyncTestDevice device, params JsonObject[] commands) =>
        device.SyncAsync([DataTypeName], commands);

    private Task<string[]?> ReadCategoriesAsync(Guid personalScopeId) =>
        fixture.Api.QueryDatabaseAsync(context =>
            context
                .Set<ShoppingCategoryOrder>()
                .Where(order => order.Id == personalScopeId)
                .Select(order => order.Categories)
                .SingleOrDefaultAsync(TestContext.Current.CancellationToken)
        );
}
