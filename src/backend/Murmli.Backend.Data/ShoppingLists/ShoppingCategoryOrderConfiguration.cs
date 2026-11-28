using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.ShoppingLists;

internal sealed class ShoppingCategoryOrderConfiguration : IEntityTypeConfiguration<ShoppingCategoryOrder>
{
    public void Configure(EntityTypeBuilder<ShoppingCategoryOrder> builder)
    {
        builder.ToTable(
            "category_orders",
            ShoppingListsSchema.Name,
            table => table.HasCheckConstraint("ck_category_orders_scope_id", "scope_id = id")
        );
        builder.MapSyncRecord("category_orders");

        builder.Property(order => order.Categories).HasColumnName("categories");
        builder.Property(order => order.CategoriesChangedAt).HasColumnName("categories_changed_at");
    }
}
