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
            table => table.HasCheckConstraint("ck_users_roles", $"roles <@ ARRAY['{UserRole.Admin}']::text[]")
        );
        builder.HasKey(user => user.Id).HasName("pk_users");
        builder.HasIndex(user => user.AuthUserId).IsUnique().HasDatabaseName("ix_users_auth_user_id");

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
    }
}
