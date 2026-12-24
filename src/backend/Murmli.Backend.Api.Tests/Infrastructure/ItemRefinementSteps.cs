using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Ai.ItemRefinements;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class ItemRefinementSteps
{
    public const string RawText = "Bananen, Brot und Tomaten";

    public static async Task<(SyncTestDevice Device, Guid ListId, Guid ItemId)> CreateRawItemAsync(ApiHost api, string text = RawText)
    {
        var device = await SyncTestDevice.SignInAsync(api);
        var listId = Guid.NewGuid();
        AssertApplied(await device.SyncShoppingAsync(device.CreateList(listId, api.TimeProvider.GetUtcNow(), "list")));
        return (device, listId, await AddRawItemAsync(api, device, listId, text));
    }

    public static async Task<Guid> AddRawItemAsync(
        ApiHost api,
        SyncTestDevice device,
        Guid listId,
        string text = RawText,
        TimeSpan deviceClockAhead = default
    )
    {
        var itemId = Guid.NewGuid();
        var fields = SyncTestDevice.ItemFields(text, "miscellaneous");
        fields["freeText"] = true;
        AssertApplied(await device.SyncShoppingAsync(device.CreateItem(listId, itemId, api.TimeProvider.GetUtcNow() + deviceClockAhead, fields)));
        return itemId;
    }

    public static async Task SetFieldAsync(ApiHost api, SyncTestDevice device, Guid listId, Guid itemId, string field, JsonNode value) =>
        AssertApplied(
            await device.SyncShoppingAsync(device.SetItemFields(listId, itemId, api.TimeProvider.GetUtcNow(), new JsonObject { [field] = value }))
        );

    public static async Task DeleteItemAsync(ApiHost api, SyncTestDevice device, Guid listId, Guid itemId) =>
        AssertApplied(await device.SyncShoppingAsync(device.DeleteItem(listId, itemId, api.TimeProvider.GetUtcNow())));

    public static Task RunAsync(ApiHost api, CancellationToken? cancellationToken = null) =>
        api.Services.GetRequiredService<ItemRefinementRunner>().RunAsync(cancellationToken ?? TestContext.Current.CancellationToken);

    public static Task<List<ItemRefinement>> ReadRefinementsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Set<ItemRefinement>().AsNoTracking().ToListAsync(TestContext.Current.CancellationToken));

    public static Task<List<AiUsage>> ReadUsagesAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Set<AiUsage>().AsNoTracking().ToListAsync(TestContext.Current.CancellationToken));

    public static async Task<(int Debits, int Reversals)> CountOrderBookingsAsync(ApiHost api, Guid accountId)
    {
        var bookings = (await CreditQueries.ReadAsync(api, accountId)).Bookings.Where(booking => booking.ActionKind == CreditActionKind.RefineShoppingListItem);
        return (bookings.Count(booking => booking.Kind == CreditBookingKind.Debit), bookings.Count(booking => booking.Kind == CreditBookingKind.Reversal));
    }

    public static string CreateArticles(params (string Name, decimal? Quantity, string? Unit, string Category)[] articles) =>
        JsonSerializer.Serialize(
            new
            {
                articles = articles.Select(article => new
                {
                    name = article.Name,
                    quantity = article.Quantity,
                    unit = article.Unit,
                    category = article.Category,
                }),
            }
        );

    private static void AssertApplied(SyncResponse response) => Assert.Equal("applied", Assert.Single(response.Results).Status);
}
