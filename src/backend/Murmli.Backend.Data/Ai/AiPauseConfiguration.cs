using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Ai;

internal sealed class AiPauseConfiguration : IEntityTypeConfiguration<AiPause>
{
    public void Configure(EntityTypeBuilder<AiPause> builder)
    {
        builder.ToTable("pause", AiSchema.Name, table => table.HasCheckConstraint("ck_pause_singleton", "singleton"));
        builder.HasKey(pause => pause.Singleton).HasName("pk_pause");

        builder.Property(pause => pause.Singleton).HasColumnName("singleton").ValueGeneratedNever();
        builder.Property(pause => pause.IsPaused).HasColumnName("is_paused").IsConcurrencyToken();

        builder.HasData(new AiPause { Singleton = true, IsPaused = false });
    }
}
