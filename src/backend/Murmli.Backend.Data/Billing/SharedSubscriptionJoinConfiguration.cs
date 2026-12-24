using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Billing;

internal sealed class SharedSubscriptionJoinConfiguration : IEntityTypeConfiguration<SharedSubscriptionJoin>
{
    public void Configure(EntityTypeBuilder<SharedSubscriptionJoin> builder)
    {
        builder.ToTable("shared_subscription_joins", BillingSchema.Name);
        builder.HasKey(join => join.Id).HasName("pk_shared_subscription_joins");
        builder
            .HasIndex(join => new { join.SharedSubscriptionId, join.AccountId })
            .IsUnique()
            .HasDatabaseName("ux_shared_subscription_joins_shared_subscription_id_account_id");
        builder.HasIndex(join => join.AccountId).HasDatabaseName("ix_shared_subscription_joins_account_id");

        builder.Property(join => join.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(join => join.SharedSubscriptionId).HasColumnName("shared_subscription_id");
        builder.Property(join => join.AccountId).HasColumnName("account_id");
        builder
            .Property(join => join.State)
            .HasColumnName("state")
            .HasConversion(state => state.Key, key => SharedSubscriptionJoinState.Get(key));
        builder.Property(join => join.EndsAt).HasColumnName("ends_at");

        // Not cascaded: the person still sees how the join ended
        builder
            .HasOne<SharedSubscription>()
            .WithMany()
            .HasForeignKey(join => join.SharedSubscriptionId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_shared_subscription_joins_shared_subscriptions");
        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(join => join.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_shared_subscription_joins_users_account_id");
    }
}
