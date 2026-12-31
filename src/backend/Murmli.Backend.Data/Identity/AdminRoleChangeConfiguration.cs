using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Identity;

internal sealed class AdminRoleChangeConfiguration : IEntityTypeConfiguration<AdminRoleChange>
{
    public void Configure(EntityTypeBuilder<AdminRoleChange> builder)
    {
        builder.ToTable("admin_role_changes", IdentitySchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_admin_role_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_admin_role_changes_account_id");
        builder.HasIndex(change => change.AuthorAccountId).HasDatabaseName("ix_admin_role_changes_author_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.IsGranted).HasColumnName("is_granted");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.AuthorAccountId).HasColumnName("author_account_id");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_admin_role_changes_users_account_id");
        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AuthorAccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_admin_role_changes_users_author_account_id");
    }
}
