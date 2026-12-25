using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class BillingSettingEntryConfiguration : IEntityTypeConfiguration<BillingSettingEntry>
{
    public void Configure(EntityTypeBuilder<BillingSettingEntry> builder)
    {
        builder.ToTable("settings", BillingSchema.Name);
        builder.HasKey(entry => entry.Name).HasName("pk_settings");

        builder.Property(entry => entry.Name).HasColumnName("name");
        builder.Property(entry => entry.Value).HasColumnName("value").IsConcurrencyToken();
    }
}
