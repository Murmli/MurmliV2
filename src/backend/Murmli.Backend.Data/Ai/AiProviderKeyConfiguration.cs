using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiProviderKeyConfiguration : IEntityTypeConfiguration<AiProviderKey>
{
    public void Configure(EntityTypeBuilder<AiProviderKey> builder)
    {
        builder.ToTable("provider_keys", AiSchema.Name);
        builder.HasKey(key => key.Id).HasName("pk_provider_keys");

        builder.Property(key => key.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(key => key.Provider).HasColumnName("provider");
        builder.Property(key => key.Name).HasColumnName("name");
        builder.Property(key => key.ProtectedKey).HasColumnName("protected_key");
        builder.Property(key => key.LastCharacters).HasColumnName("last_characters");
        // Deliberately not unique: EF Core cannot swap two values under a unique index, the version of the list protects the order
        builder.Property(key => key.Position).HasColumnName("position");
    }
}
