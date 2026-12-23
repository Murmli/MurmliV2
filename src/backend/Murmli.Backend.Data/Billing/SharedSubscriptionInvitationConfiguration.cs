using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class SharedSubscriptionInvitationConfiguration : IEntityTypeConfiguration<SharedSubscriptionInvitation>
{
    public void Configure(EntityTypeBuilder<SharedSubscriptionInvitation> builder)
    {
        builder.ToTable("shared_subscription_invitations", BillingSchema.Name);
        builder.HasKey(invitation => invitation.Id).HasName("pk_shared_subscription_invitations");
        builder.HasIndex(invitation => invitation.SecretHash).IsUnique().HasDatabaseName("ux_shared_subscription_invitations_secret_hash");
        builder
            .HasIndex(invitation => invitation.SharedSubscriptionId)
            .HasDatabaseName("ix_shared_subscription_invitations_shared_subscription_id");

        builder.Property(invitation => invitation.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(invitation => invitation.SharedSubscriptionId).HasColumnName("shared_subscription_id");
        builder.Property(invitation => invitation.SecretHash).HasColumnName("secret_hash");
        builder.Property(invitation => invitation.ExpiresAt).HasColumnName("expires_at");
        builder.Property(invitation => invitation.IsRevoked).HasColumnName("is_revoked");

        builder
            .HasOne<SharedSubscription>()
            .WithMany()
            .HasForeignKey(invitation => invitation.SharedSubscriptionId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_shared_subscription_invitations_shared_subscriptions");
    }
}
