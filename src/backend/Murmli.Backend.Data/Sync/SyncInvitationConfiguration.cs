using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Sync;

internal sealed class SyncInvitationConfiguration : IEntityTypeConfiguration<SyncInvitation>
{
    public void Configure(EntityTypeBuilder<SyncInvitation> builder)
    {
        builder.ToTable("invitations", SyncSchema.Name);
        builder.HasKey(invitation => invitation.Id).HasName("pk_invitations");
        builder.HasIndex(invitation => invitation.SecretHash).IsUnique().HasDatabaseName("ux_invitations_secret_hash");
        builder
            .HasIndex(invitation => new { invitation.ScopeId, invitation.ExpiresAt })
            .HasDatabaseName("ix_invitations_scope_id_expires_at");
        builder.HasIndex(invitation => invitation.ExpiresAt).HasDatabaseName("ix_invitations_expires_at");

        builder.Property(invitation => invitation.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(invitation => invitation.ScopeId).HasColumnName("scope_id");
        builder.Property(invitation => invitation.SecretHash).HasColumnName("secret_hash");
        builder.Property(invitation => invitation.ExpiresAt).HasColumnName("expires_at");
        builder.Property(invitation => invitation.EndedAt).HasColumnName("ended_at");

        builder
            .HasOne<SyncScope>()
            .WithMany()
            .HasForeignKey(invitation => invitation.ScopeId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_invitations_scopes_scope_id");
    }
}
