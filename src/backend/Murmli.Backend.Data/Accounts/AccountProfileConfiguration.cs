using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.Accounts;

internal sealed class AccountProfileConfiguration : IEntityTypeConfiguration<AccountProfile>
{
    public void Configure(EntityTypeBuilder<AccountProfile> builder)
    {
        builder.ToTable("profiles", AccountsSchema.Name, table => table.HasCheckConstraint("ck_profiles_scope_id", "scope_id = id"));
        builder.MapSyncRecord("profiles");

        builder.Property(profile => profile.DisplayName).HasColumnName("display_name");
        builder.Property(profile => profile.DisplayNameConfirmed).HasColumnName("display_name_confirmed");
    }
}
