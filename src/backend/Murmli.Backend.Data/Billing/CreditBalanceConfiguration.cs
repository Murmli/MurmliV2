using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Billing;

internal sealed class CreditBalanceConfiguration : IEntityTypeConfiguration<CreditBalance>
{
    public void Configure(EntityTypeBuilder<CreditBalance> builder)
    {
        builder.ToTable("balances", BillingSchema.Name);
        builder.HasKey(balance => balance.AccountId).HasName("pk_balances");

        builder.Property(balance => balance.AccountId).HasColumnName("account_id").ValueGeneratedNever();
        builder.Property(balance => balance.IsRefundLocked).HasColumnName("is_refund_locked").HasDefaultValue(false);

        builder
            .HasOne<User>()
            .WithOne()
            .HasForeignKey<CreditBalance>(balance => balance.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_balances_users_account_id");
    }
}
