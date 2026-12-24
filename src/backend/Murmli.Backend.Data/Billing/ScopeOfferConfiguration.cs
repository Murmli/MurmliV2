using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Data.Billing;

internal sealed class ScopeOfferConfiguration : IEntityTypeConfiguration<ScopeOffer>
{
    public void Configure(EntityTypeBuilder<ScopeOffer> builder)
    {
        builder.ToTable("scope_offers", BillingSchema.Name);
        builder.HasKey(offer => new { offer.ScopeId, offer.RecipientMemberId }).HasName("pk_scope_offers");
        builder.HasIndex(offer => offer.RecipientMemberId).HasDatabaseName("ix_scope_offers_recipient_member_id");
        builder.HasIndex(offer => offer.SenderMemberId).HasDatabaseName("ix_scope_offers_sender_member_id");

        builder.Property(offer => offer.ScopeId).HasColumnName("scope_id");
        builder.Property(offer => offer.RecipientMemberId).HasColumnName("recipient_member_id");
        builder.Property(offer => offer.SenderMemberId).HasColumnName("sender_member_id");
        builder.Property(offer => offer.ExpiresAt).HasColumnName("expires_at");
        builder
            .Property(offer => offer.Answer)
            .HasColumnName("answer")
            // EF never calls a converter for NULL
            .HasConversion(answer => answer!.Key, key => ScopeOfferAnswer.Get(key));

        // The offer ends when its list is deleted or one of the two leaves the shared subscription
        builder
            .HasOne<SyncScope>()
            .WithMany()
            .HasForeignKey(offer => offer.ScopeId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_scope_offers_scopes_scope_id");
        builder
            .HasOne<SharedSubscriptionMember>()
            .WithMany()
            .HasForeignKey(offer => offer.RecipientMemberId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_scope_offers_shared_subscription_members_recipient");
        builder
            .HasOne<SharedSubscriptionMember>()
            .WithMany()
            .HasForeignKey(offer => offer.SenderMemberId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_scope_offers_shared_subscription_members_sender");
    }
}
