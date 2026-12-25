using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiModelPriceConfiguration : IEntityTypeConfiguration<AiModelPrice>
{
    public void Configure(EntityTypeBuilder<AiModelPrice> builder)
    {
        builder.ToTable("model_prices", AiSchema.Name, table =>
            table.HasCheckConstraint("ck_model_prices_amounts", "input_per_million_tokens >= 0 AND output_per_million_tokens >= 0")
        );
        builder.HasKey(price => price.Id).HasName("pk_model_prices");
        builder.HasIndex(price => new { price.Model, price.ValidFrom }).IsUnique().HasDatabaseName("ux_model_prices_model_valid_from");

        builder.Property(price => price.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(price => price.Model).HasColumnName("model");
        builder.Property(price => price.ValidFrom).HasColumnName("valid_from").IsConcurrencyToken();
        builder
            .Property(price => price.InputPerMillionTokens)
            .HasColumnName("input_per_million_tokens")
            .HasPrecision(12, 6)
            .IsConcurrencyToken();
        builder
            .Property(price => price.OutputPerMillionTokens)
            .HasColumnName("output_per_million_tokens")
            .HasPrecision(12, 6)
            .IsConcurrencyToken();
    }
}
