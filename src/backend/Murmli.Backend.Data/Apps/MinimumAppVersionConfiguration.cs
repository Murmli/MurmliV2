using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Apps;

internal sealed class MinimumAppVersionConfiguration : IEntityTypeConfiguration<MinimumAppVersion>
{
    public void Configure(EntityTypeBuilder<MinimumAppVersion> builder)
    {
        builder.ToTable("minimum_versions", AppSchema.Name);
        builder.HasKey(minimum => minimum.Platform).HasName("pk_minimum_versions");

        builder.Property(minimum => minimum.Platform).HasColumnName("platform");
        builder.Property(minimum => minimum.Version).HasColumnName("version").IsConcurrencyToken();

        builder.HasData(AppPlatform.Items.Select(platform => new MinimumAppVersion { Platform = platform.Key }));
    }
}
