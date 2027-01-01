using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Identity;

internal sealed class AccountLockChangeConfiguration : IEntityTypeConfiguration<AccountLockChange>
{
    public void Configure(EntityTypeBuilder<AccountLockChange> builder)
    {
        builder.ToTable("account_lock_changes", IdentitySchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_account_lock_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_account_lock_changes_account_id");
        builder.HasIndex(change => change.AuthorAccountId).HasDatabaseName("ix_account_lock_changes_author_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.IsLocked).HasColumnName("is_locked");
        builder.Property(change => change.Reason).HasColumnName("reason");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.AuthorAccountId).HasColumnName("author_account_id");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_account_lock_changes_users_account_id");
        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AuthorAccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_account_lock_changes_users_author_account_id");
    }
}
