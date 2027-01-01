using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Extensions;

namespace Murmli.Backend.Data.Identity;

internal sealed class AiLockChangeConfiguration : IEntityTypeConfiguration<AiLockChange>
{
    public void Configure(EntityTypeBuilder<AiLockChange> builder) => builder.MapLockChange("ai_lock_changes");
}
