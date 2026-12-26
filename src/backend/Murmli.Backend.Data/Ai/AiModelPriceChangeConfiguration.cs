using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiModelPriceChangeConfiguration : IEntityTypeConfiguration<AiModelPriceChange>
{
    public void Configure(EntityTypeBuilder<AiModelPriceChange> builder)
    {
        builder.ToTable("model_price_changes", AiSchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_model_price_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_model_price_changes_account_id");

        // Deliberately without the id of the price: the row stays when the price goes
        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.Model).HasColumnName("model");
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.OldValidFrom).HasColumnName("old_valid_from");
        builder.Property(change => change.OldInputPerMillionTokens).HasColumnName("old_input_per_million_tokens").HasPrecision(12, 6);
        builder.Property(change => change.OldOutputPerMillionTokens).HasColumnName("old_output_per_million_tokens").HasPrecision(12, 6);
        builder.Property(change => change.NewValidFrom).HasColumnName("new_valid_from");
        builder.Property(change => change.NewInputPerMillionTokens).HasColumnName("new_input_per_million_tokens").HasPrecision(12, 6);
        builder.Property(change => change.NewOutputPerMillionTokens).HasColumnName("new_output_per_million_tokens").HasPrecision(12, 6);

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_model_price_changes_users_account_id");
    }
}
