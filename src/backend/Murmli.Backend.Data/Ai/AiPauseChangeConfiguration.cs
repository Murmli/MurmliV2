using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiPauseChangeConfiguration : IEntityTypeConfiguration<AiPauseChange>
{
    public void Configure(EntityTypeBuilder<AiPauseChange> builder)
    {
        builder.ToTable("pause_changes", AiSchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_pause_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_pause_changes_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.IsPaused).HasColumnName("is_paused");
        builder.Property(change => change.Reason).HasColumnName("reason");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_pause_changes_users_account_id");
    }
}
