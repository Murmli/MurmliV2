using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Data.Sync;

namespace Murmli.Backend.Data.Extensions;

internal static class EntityTypeBuilderExtensions
{
    public static void MapSyncRecord<TRecord>(this EntityTypeBuilder<TRecord> builder, string table)
        where TRecord : SyncRecord
    {
        builder.HasKey(record => record.Id).HasName($"pk_{table}");
        builder.HasIndex(record => new { record.ScopeId, record.Version }).HasDatabaseName($"ix_{table}_scope_id_version");

        builder.Property(record => record.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(record => record.ScopeId).HasColumnName("scope_id");
        builder.Property(record => record.Version).HasColumnName("version");

        builder
            .HasOne<SyncScope>()
            .WithMany()
            .HasForeignKey(record => record.ScopeId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName($"fk_{table}_scopes_scope_id");
    }

    public static void MapAccountChange<TChange>(this EntityTypeBuilder<TChange> builder, string table)
        where TChange : AccountChange
    {
        builder.ToTable(table, IdentitySchema.Name);
        builder.HasKey(change => change.Id).HasName($"pk_{table}");
        builder.HasIndex(change => change.AccountId).HasDatabaseName($"ix_{table}_account_id");
        builder.HasIndex(change => change.AuthorAccountId).HasDatabaseName($"ix_{table}_author_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.AuthorAccountId).HasColumnName("author_account_id");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName($"fk_{table}_users_account_id");
        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AuthorAccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName($"fk_{table}_users_author_account_id");
    }

    public static void MapLockChange<TChange>(this EntityTypeBuilder<TChange> builder, string table)
        where TChange : LockChange
    {
        builder.MapAccountChange(table);

        builder.Property(change => change.IsLocked).HasColumnName("is_locked");
        builder.Property(change => change.Reason).HasColumnName("reason");
    }
}
