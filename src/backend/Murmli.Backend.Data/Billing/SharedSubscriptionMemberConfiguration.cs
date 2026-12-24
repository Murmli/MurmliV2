using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Billing;

internal sealed class SharedSubscriptionMemberConfiguration : IEntityTypeConfiguration<SharedSubscriptionMember>
{
    public void Configure(EntityTypeBuilder<SharedSubscriptionMember> builder)
    {
        builder.ToTable("shared_subscription_members", BillingSchema.Name);
        builder.HasKey(member => member.Id).HasName("pk_shared_subscription_members");
        builder.HasIndex(member => member.AccountId).IsUnique().HasDatabaseName("ux_shared_subscription_members_account_id");
        builder.HasIndex(member => member.SharedSubscriptionId).HasDatabaseName("ix_shared_subscription_members_shared_subscription_id");

        builder.Property(member => member.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(member => member.SharedSubscriptionId).HasColumnName("shared_subscription_id");
        builder.Property(member => member.AccountId).HasColumnName("account_id");

        builder
            .HasOne<SharedSubscription>()
            .WithMany()
            .HasForeignKey(member => member.SharedSubscriptionId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_shared_subscription_members_shared_subscriptions");
        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(member => member.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_shared_subscription_members_users_account_id");
    }
}
