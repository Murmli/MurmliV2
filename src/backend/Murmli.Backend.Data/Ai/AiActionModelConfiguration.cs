using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiActionModelConfiguration : IEntityTypeConfiguration<AiActionModel>
{
    public void Configure(EntityTypeBuilder<AiActionModel> builder)
    {
        builder.ToTable("action_models", AiSchema.Name);
        builder.HasKey(model => model.ActionKind).HasName("pk_action_models");

        builder.Property(model => model.ActionKind).HasColumnName("action_kind");
        builder.Property(model => model.Provider).HasColumnName("provider").IsConcurrencyToken();
        builder.Property(model => model.Model).HasColumnName("model").IsConcurrencyToken();
    }
}
