using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class CreditLotConfiguration : IEntityTypeConfiguration<CreditLot>
{
    public void Configure(EntityTypeBuilder<CreditLot> builder)
    {
        builder.ToTable(
            "lots",
            BillingSchema.Name,
            table =>
            {
                table.HasCheckConstraint("ck_lots_amount", "amount > 0");
                table.HasCheckConstraint("ck_lots_period", "(subscription_id IS NULL) = (period_starts_at IS NULL)");
            }
        );
        builder.HasKey(lot => lot.Id).HasName("pk_lots");
        builder.HasIndex(lot => lot.AccountId).HasDatabaseName("ix_lots_account_id");
        // Not per account: a subscription that moves to another account brings the quota of a period only once
        builder
            .HasIndex(lot => new { lot.SubscriptionId, lot.PeriodStartsAt })
            .IsUnique()
            .HasDatabaseName("ux_lots_subscription_id_period_starts_at");

        builder.Property(lot => lot.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(lot => lot.AccountId).HasColumnName("account_id");
        builder.Property(lot => lot.Kind).HasColumnName("kind").HasConversion(kind => kind.Key, key => CreditBookingKind.Get(key));
        builder.Property(lot => lot.Amount).HasColumnName("amount");
        builder.Property(lot => lot.SubscriptionId).HasColumnName("subscription_id");
        builder.Property(lot => lot.PeriodStartsAt).HasColumnName("period_starts_at");
        builder.Property(lot => lot.Remaining).HasColumnName("remaining");
        builder.Property(lot => lot.ExpiresAt).HasColumnName("expires_at");
        builder.Property(lot => lot.ExpiredAt).HasColumnName("expired_at");
        builder.Property(lot => lot.CreatedAt).HasColumnName("created_at");

        builder
            .HasOne<CreditBalance>()
            .WithMany()
            .HasForeignKey(lot => lot.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_lots_balances_account_id");
    }
}
