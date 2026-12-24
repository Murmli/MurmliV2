using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Data.ShoppingLists;

namespace Murmli.Backend.Data.Ai;

internal sealed class ItemRefinementConfiguration : IEntityTypeConfiguration<ItemRefinement>
{
    public void Configure(EntityTypeBuilder<ItemRefinement> builder)
    {
        builder.ToTable("item_refinements", AiSchema.Name);
        builder.HasKey(refinement => refinement.ItemId).HasName("pk_item_refinements");
        builder.HasIndex(refinement => refinement.AccountId).HasDatabaseName("ix_item_refinements_account_id");

        builder.Property(refinement => refinement.ItemId).HasColumnName("item_id").ValueGeneratedNever();
        builder.Property(refinement => refinement.AccountId).HasColumnName("account_id");
        builder.Property(refinement => refinement.CheckedChangedAt).HasColumnName("checked_changed_at");
        builder.Property(refinement => refinement.NextAttemptAt).HasColumnName("next_attempt_at");
        builder.Property(refinement => refinement.FailedAttempts).HasColumnName("failed_attempts");
        builder.Property(refinement => refinement.Articles).HasColumnName("articles").HasColumnType("jsonb");

        builder
            .HasOne<ShoppingListItem>()
            .WithOne()
            .HasForeignKey<ItemRefinement>(refinement => refinement.ItemId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_item_refinements_items_item_id");
        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(refinement => refinement.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_item_refinements_users_account_id");
    }
}
