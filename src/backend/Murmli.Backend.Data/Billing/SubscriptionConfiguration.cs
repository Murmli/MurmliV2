using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class SubscriptionConfiguration : IEntityTypeConfiguration<Subscription>
{
    public void Configure(EntityTypeBuilder<Subscription> builder)
    {
        builder.ToTable("subscriptions", BillingSchema.Name);
        builder.HasKey(subscription => new { subscription.AccountId, subscription.Id }).HasName("pk_subscriptions");

        builder.Property(subscription => subscription.AccountId).HasColumnName("account_id");
        builder.Property(subscription => subscription.Id).HasColumnName("id");
        builder.Property(subscription => subscription.ProductId).HasColumnName("product_id");
        builder.Property(subscription => subscription.Environment).HasColumnName("environment");
        builder.Property(subscription => subscription.Status).HasColumnName("status");
        builder.Property(subscription => subscription.GivesAccess).HasColumnName("gives_access");
        builder.Property(subscription => subscription.AutoRenewalStatus).HasColumnName("auto_renewal_status");
        builder.Property(subscription => subscription.PeriodStartsAt).HasColumnName("period_starts_at");
        builder.Property(subscription => subscription.PeriodEndsAt).HasColumnName("period_ends_at");
        builder.Property(subscription => subscription.PaidPeriodStartsAt).HasColumnName("paid_period_starts_at");
        builder.Property(subscription => subscription.PaidPeriodEndsAt).HasColumnName("paid_period_ends_at");
        builder.Property(subscription => subscription.RefundedPeriodStartsAt).HasColumnName("refunded_period_starts_at");
        builder.Property(subscription => subscription.ActiveUntil).HasColumnName("active_until");
        builder.Property(subscription => subscription.ManagementUrl).HasColumnName("management_url");
        builder.Property(subscription => subscription.FetchedAt).HasColumnName("fetched_at");

        builder
            .HasOne<CreditBalance>()
            .WithMany()
            .HasForeignKey(subscription => subscription.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_subscriptions_balances_account_id");
    }
}
