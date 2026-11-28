using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;

internal sealed class TestPreferenceConfiguration : IEntityTypeConfiguration<TestPreference>
{
    public void Configure(EntityTypeBuilder<TestPreference> builder)
    {
        builder.ToTable(
            "preferences",
            SyncTestSchema.Name,
            table =>
            {
                table.ExcludeFromMigrations();
                table.HasCheckConstraint("ck_preferences_scope_id", "scope_id = id");
            }
        );
        builder.HasKey(preference => preference.Id).HasName("pk_preferences");
        builder.HasIndex(preference => new { preference.ScopeId, preference.Version }).HasDatabaseName("ix_preferences_scope_id_version");

        builder.Property(preference => preference.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(preference => preference.ScopeId).HasColumnName("scope_id");
        builder.Property(preference => preference.Version).HasColumnName("version");
        builder.Property(preference => preference.Tags).HasColumnName("tags");
        builder.Property(preference => preference.TagsChangedAt).HasColumnName("tags_changed_at");
        builder.Property(preference => preference.Muted).HasColumnName("muted");
        builder.Property(preference => preference.MutedChangedAt).HasColumnName("muted_changed_at");

        builder
            .HasOne<SyncScope>()
            .WithMany()
            .HasForeignKey(preference => preference.ScopeId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_preferences_scopes_scope_id");
    }
}
