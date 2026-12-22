using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class RevenueCatReconciliationConfiguration : IEntityTypeConfiguration<RevenueCatReconciliation>
{
    public void Configure(EntityTypeBuilder<RevenueCatReconciliation> builder)
    {
        builder.ToTable(
            "revenuecat_reconciliation",
            BillingSchema.Name,
            table => table.HasCheckConstraint("ck_revenuecat_reconciliation_singleton", "singleton")
        );
        builder.HasKey(reconciliation => reconciliation.Singleton).HasName("pk_revenuecat_reconciliation");

        builder.Property(reconciliation => reconciliation.Singleton).HasColumnName("singleton").ValueGeneratedNever();
        builder.Property(reconciliation => reconciliation.NextRunAt).HasColumnName("next_run_at");

        builder.HasData(new RevenueCatReconciliation { Singleton = true, NextRunAt = DateTimeOffset.UnixEpoch });
    }
}
