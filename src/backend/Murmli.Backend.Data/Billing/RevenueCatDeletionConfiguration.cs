using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class RevenueCatDeletionConfiguration : IEntityTypeConfiguration<RevenueCatDeletion>
{
    public void Configure(EntityTypeBuilder<RevenueCatDeletion> builder)
    {
        // Without a foreign key on purpose: the row outlives its account
        builder.ToTable("revenuecat_deletions", BillingSchema.Name);
        builder.HasKey(deletion => deletion.AccountId).HasName("pk_revenuecat_deletions");

        builder.Property(deletion => deletion.AccountId).HasColumnName("account_id").ValueGeneratedNever();
        builder.Property(deletion => deletion.DeletedAt).HasColumnName("deleted_at");
    }
}
