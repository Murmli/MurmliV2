using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Apps;

internal sealed class MinimumAppVersionChangeConfiguration : IEntityTypeConfiguration<MinimumAppVersionChange>
{
    public void Configure(EntityTypeBuilder<MinimumAppVersionChange> builder)
    {
        builder.ToTable("minimum_version_changes", AppSchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_minimum_version_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_minimum_version_changes_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.Platform).HasColumnName("platform");
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.OldVersion).HasColumnName("old_version");
        builder.Property(change => change.NewVersion).HasColumnName("new_version");
        builder.Property(change => change.Reason).HasColumnName("reason");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_minimum_version_changes_users_account_id");
    }
}
