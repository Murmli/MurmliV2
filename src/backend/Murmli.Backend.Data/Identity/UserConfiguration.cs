using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Identity;

internal sealed class UserConfiguration : IEntityTypeConfiguration<User>
{
    public void Configure(EntityTypeBuilder<User> builder)
    {
        builder.ToTable(
            "users",
            IdentitySchema.Name,
            table =>
            {
                table.HasCheckConstraint("ck_users_roles", $"roles <@ ARRAY['{UserRole.Admin}']::text[]");
                table.HasCheckConstraint("ck_users_ai_lock", "NOT is_ai_locked OR ai_excluded_until IS NOT NULL");
                table.HasCheckConstraint(
                    "ck_users_lock",
                    $"NOT is_locked OR (ai_excluded_until IS NOT NULL AND NOT '{UserRole.Admin}' = ANY (roles))"
                );
            }
        );
        builder.HasKey(user => user.Id).HasName("pk_users");
        builder.HasIndex(user => user.AuthUserId).IsUnique().HasDatabaseName("ix_users_auth_user_id");
        builder
            .HasIndex(user => user.AiExcludedUntil)
            .HasFilter("ai_excluded_until IS NOT NULL")
            .HasDatabaseName("ix_users_ai_excluded_until");

        builder.Property(user => user.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(user => user.AuthUserId).HasColumnName("auth_user_id");
        builder.Property(user => user.CreatedAt).HasColumnName("created_at");
        builder.Property(user => user.DeletionStartedAt).HasColumnName("deletion_started_at");
        builder.Property(user => user.LastRequestOn).HasColumnName("last_request_on");
        builder.Property(user => user.DisplayName).HasColumnName("display_name");
        builder.Property(user => user.DisplayNameConfirmedAt).HasColumnName("display_name_confirmed_at");
        builder.Property(user => user.DisplayNameChangedOn).HasColumnName("display_name_changed_on");
        builder.Property(user => user.DisplayNameChangeCount).HasColumnName("display_name_change_count");
        builder.Property(user => user.Roles).HasColumnName("roles").HasDefaultValueSql("'{}'");
        builder.Property(user => user.IsAiLocked).HasColumnName("is_ai_locked").HasDefaultValue(false);
        builder.Property(user => user.IsLocked).HasColumnName("is_locked").HasDefaultValue(false);
        builder.Property(user => user.AiExcludedUntil).HasColumnName("ai_excluded_until");
    }
}
