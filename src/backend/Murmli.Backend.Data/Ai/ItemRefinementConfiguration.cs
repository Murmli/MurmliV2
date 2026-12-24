using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Data.Ai;

internal sealed class ItemRefinementConfiguration : IEntityTypeConfiguration<ItemRefinement>
{
    public void Configure(EntityTypeBuilder<ItemRefinement> builder)
    {
        builder.ToTable("item_refinements", AiSchema.Name);
        builder.HasKey(refinement => refinement.ItemId).HasName("pk_item_refinements");
        builder.HasIndex(refinement => refinement.AccountId).HasDatabaseName("ix_item_refinements_account_id");

        builder.Property(refinement => refinement.ItemId).HasColumnName("item_id").ValueGeneratedNever();
        builder.Property(refinement => refinement.OrderId).HasColumnName("order_id");
        builder.Property(refinement => refinement.AccountId).HasColumnName("account_id");
        builder.Property(refinement => refinement.CheckedChangedAt).HasColumnName("checked_changed_at");
        builder.Property(refinement => refinement.NextAttemptAt).HasColumnName("next_attempt_at");
        builder.Property(refinement => refinement.FailedAttempts).HasColumnName("failed_attempts");
        builder.Property(refinement => refinement.Articles).HasColumnName("articles").HasColumnType("jsonb");

        // Not on the item: the order outlives it until its credits are back. It outlives the account too, which need not have paid for it.
        // Not on the account: the insert would wait for a deletion that waits for the balance this order has locked.
        builder
            .HasOne<CreditBalance>()
            .WithMany()
            .HasForeignKey(refinement => refinement.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_item_refinements_balances_account_id");
    }
}
