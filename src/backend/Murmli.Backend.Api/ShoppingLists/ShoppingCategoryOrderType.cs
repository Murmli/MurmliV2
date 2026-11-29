using Murmli.Backend.Data.ShoppingLists;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.DataTypes;

namespace Murmli.Backend.Api.ShoppingLists;

internal sealed class ShoppingCategoryOrderType : SyncDataType<ShoppingCategoryOrder>
{
    public const string DataTypeName = "shoppingCategoryOrder";

    protected override void Define(SyncDataTypeBuilder<ShoppingCategoryOrder> type)
    {
        type.Named(DataTypeName, SyncScope.PersonalKind).SingletonInScope();
        type.Field("categories", order => order.Categories, order => order.CategoriesChangedAt, SyncFieldTypes.KeyList(ShoppingCatalog.Categories))
            .RequiredOnCreate();
    }
}
