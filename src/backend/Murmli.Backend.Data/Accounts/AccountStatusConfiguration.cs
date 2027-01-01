using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.Accounts;

internal sealed class AccountStatusConfiguration : IEntityTypeConfiguration<AccountStatus>
{
    public void Configure(EntityTypeBuilder<AccountStatus> builder)
    {
        builder.ToTable("statuses", AccountsSchema.Name, table => table.HasCheckConstraint("ck_statuses_scope_id", "scope_id = id"));
        builder.MapSyncRecord("statuses");

        builder.Property(status => status.MayWrite).HasColumnName("may_write");
        builder.Property(status => status.MayShare).HasColumnName("may_share");
        builder.Property(status => status.MayTakeOverOwnership).HasColumnName("may_take_over_ownership");
        builder.Property(status => status.Reason).HasColumnName("reason");
        builder.Property(status => status.IsRefundLocked).HasColumnName("is_refund_locked");
        builder.Property(status => status.IsAiLocked).HasColumnName("is_ai_locked").HasDefaultValue(false);
        builder.Property(status => status.IsLocked).HasColumnName("is_locked").HasDefaultValue(false);
        builder.Property(status => status.IsAiPaused).HasColumnName("is_ai_paused").HasDefaultValue(false);
    }
}
