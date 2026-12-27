using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiProviderKeyChangeConfiguration : IEntityTypeConfiguration<AiProviderKeyChange>
{
    public void Configure(EntityTypeBuilder<AiProviderKeyChange> builder)
    {
        builder.ToTable("provider_key_changes", AiSchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_provider_key_changes");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_provider_key_changes_account_id");

        // Deliberately without the id of the key: the row stays when the key goes
        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.Provider).HasColumnName("provider");
        builder.Property(change => change.Name).HasColumnName("name");
        builder.Property(change => change.LastCharacters).HasColumnName("last_characters");
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.OldPosition).HasColumnName("old_position");
        builder.Property(change => change.NewPosition).HasColumnName("new_position");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_provider_key_changes_users_account_id");
    }
}
