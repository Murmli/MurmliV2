using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiUsageConfiguration : IEntityTypeConfiguration<AiUsage>
{
    public void Configure(EntityTypeBuilder<AiUsage> builder)
    {
        builder.ToTable("usages", AiSchema.Name);
        builder.HasKey(usage => usage.Id).HasName("pk_usages");
        builder.HasIndex(usage => usage.AnsweredAt).HasDatabaseName("ix_usages_answered_at");

        builder.Property(usage => usage.Id).HasColumnName("id").ValueGeneratedNever();
        // Deliberately no foreign key: the row stays when the debit goes with the account that paid
        builder.Property(usage => usage.OrderId).HasColumnName("order_id");
        builder
            .Property(usage => usage.ActionKind)
            .HasColumnName("action_kind")
            .HasConversion(actionKind => actionKind.Key, key => CreditActionKind.Get(key));
        builder.Property(usage => usage.Model).HasColumnName("model");
        builder.Property(usage => usage.InputTokens).HasColumnName("input_tokens");
        builder.Property(usage => usage.OutputTokens).HasColumnName("output_tokens");
        builder.Property(usage => usage.AnsweredAt).HasColumnName("answered_at");
    }
}
