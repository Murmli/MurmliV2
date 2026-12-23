using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Billing;

internal sealed class SharedSubscriptionConfiguration : IEntityTypeConfiguration<SharedSubscription>
{
    public void Configure(EntityTypeBuilder<SharedSubscription> builder)
    {
        builder.ToTable("shared_subscriptions", BillingSchema.Name);
        builder.HasKey(shared => shared.Id).HasName("pk_shared_subscriptions");
        builder.HasIndex(shared => shared.PayerAccountId).IsUnique().HasDatabaseName("ux_shared_subscriptions_payer_account_id");

        builder.Property(shared => shared.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(shared => shared.PayerAccountId).HasColumnName("payer_account_id");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(shared => shared.PayerAccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_shared_subscriptions_users_payer_account_id");
    }
}
