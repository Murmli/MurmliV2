using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.Accounts;

internal sealed class AccountSettingsConfiguration : IEntityTypeConfiguration<AccountSettings>
{
    public void Configure(EntityTypeBuilder<AccountSettings> builder)
    {
        builder.ToTable("settings", AccountsSchema.Name, table => table.HasCheckConstraint("ck_settings_scope_id", "scope_id = id"));
        builder.MapSyncRecord("settings");

        builder.Property(settings => settings.Language).HasColumnName("language");
        builder.Property(settings => settings.LanguageChangedAt).HasColumnName("language_changed_at");
        builder.Property(settings => settings.SendErrorReports).HasColumnName("send_error_reports");
        builder.Property(settings => settings.SendErrorReportsChangedAt).HasColumnName("send_error_reports_changed_at");
    }
}
