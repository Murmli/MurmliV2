using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.Identity;

internal sealed class AdminRoleChangeConfiguration : IEntityTypeConfiguration<AdminRoleChange>
{
    public void Configure(EntityTypeBuilder<AdminRoleChange> builder)
    {
        builder.MapAccountChange("admin_role_changes");

        builder.Property(change => change.IsGranted).HasColumnName("is_granted");
    }
}
