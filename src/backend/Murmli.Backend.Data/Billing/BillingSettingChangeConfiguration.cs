using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Billing;

internal sealed class BillingSettingChangeConfiguration : IEntityTypeConfiguration<BillingSettingChange>
{
    public void Configure(EntityTypeBuilder<BillingSettingChange> builder)
    {
        builder.ToTable("setting_changes", BillingSchema.Name);
        builder.HasKey(change => change.Id).HasName("pk_setting_changes");
        builder.HasIndex(change => new { change.SettingName, change.ChangedAt }).HasDatabaseName("ix_setting_changes_setting_name_changed_at");
        builder.HasIndex(change => change.AccountId).HasDatabaseName("ix_setting_changes_account_id");

        builder.Property(change => change.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(change => change.SettingName).HasColumnName("setting_name");
        builder.Property(change => change.AccountId).HasColumnName("account_id");
        builder.Property(change => change.ChangedAt).HasColumnName("changed_at");
        builder.Property(change => change.OldValue).HasColumnName("old_value");
        builder.Property(change => change.NewValue).HasColumnName("new_value");

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(change => change.AccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_setting_changes_users_account_id");
    }
}
