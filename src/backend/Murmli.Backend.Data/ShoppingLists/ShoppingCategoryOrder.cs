using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Data.ShoppingLists;

public class ShoppingCategoryOrder : SyncRecord
{
    public string[] Categories { get; set; } = [];

    public DateTimeOffset CategoriesChangedAt { get; set; }
}
