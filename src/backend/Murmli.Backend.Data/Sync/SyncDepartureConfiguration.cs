using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Data.Sync;

internal sealed class SyncDepartureConfiguration : IEntityTypeConfiguration<SyncDeparture>
{
    public void Configure(EntityTypeBuilder<SyncDeparture> builder)
    {
        builder.ToTable("departures", SyncSchema.Name);
        builder.HasKey(departure => new { departure.AccountId, departure.ScopeId }).HasName("pk_departures");

        builder.Property(departure => departure.AccountId).HasColumnName("account_id").ValueGeneratedNever();
        // Without a foreign key to the scope: a leave stays the account's own removal after the owner deletes the scope
        builder.Property(departure => departure.ScopeId).HasColumnName("scope_id").ValueGeneratedNever();

        builder
            .HasOne<User>()
            .WithMany()
            .HasForeignKey(departure => departure.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_departures_users_account_id");
    }
}
