using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiActionModelChangeConfiguration : IEntityTypeConfiguration<AiActionModelChange>
{
    public void Configure(EntityTypeBuilder<AiActionModelChange> builder)
    {
        builder.ToTable("action_model_changes", AiSchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_action_model_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_action_model_changes_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.ActionKind).HasColumnName("action_kind");
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.OldProvider).HasColumnName("old_provider");
        builder.Property(change => change.OldModel).HasColumnName("old_model");
        builder.Property(change => change.NewProvider).HasColumnName("new_provider");
        builder.Property(change => change.NewModel).HasColumnName("new_model");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_action_model_changes_users_account_id");
    }
}
