using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.Identity;

internal sealed class AccountLockChangeConfiguration : IEntityTypeConfiguration<AccountLockChange>
{
    public void Configure(EntityTypeBuilder<AccountLockChange> builder) => builder.MapLockChange("account_lock_changes");
}
