using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiProviderKeyListConfiguration : IEntityTypeConfiguration<AiProviderKeyList>
{
    public void Configure(EntityTypeBuilder<AiProviderKeyList> builder)
    {
        builder.ToTable("provider_key_lists", AiSchema.Name);
        builder.HasKey(list => list.Provider).HasName("pk_provider_key_lists");

        builder.Property(list => list.Provider).HasColumnName("provider");
        builder.Property(list => list.Version).HasColumnName("version").IsConcurrencyToken();
    }
}
