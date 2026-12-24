using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class CreditBookingConfiguration : IEntityTypeConfiguration<CreditBooking>
{
    public void Configure(EntityTypeBuilder<CreditBooking> builder)
    {
        builder.ToTable("bookings", BillingSchema.Name);
        builder.HasKey(booking => booking.Id).HasName("pk_bookings");
        builder
            .HasIndex(booking => new { booking.AccountId, booking.OperationId })
            .IsUnique()
            .HasDatabaseName("ux_bookings_account_id_operation_id");
        builder
            .HasIndex(booking => new
            {
                booking.AccountId,
                booking.BookedAt,
                booking.Id,
            })
            .HasDatabaseName("ix_bookings_account_id_booked_at_id");
        builder.HasIndex(booking => booking.OrderingAccountId).HasDatabaseName("ix_bookings_ordering_account_id");

        builder.Property(booking => booking.Id).HasColumnName("id").ValueGeneratedNever();
        builder.Property(booking => booking.AccountId).HasColumnName("account_id");
        builder.Property(booking => booking.OperationId).HasColumnName("operation_id");
        builder
            .Property(booking => booking.Kind)
            .HasColumnName("kind")
            .HasConversion(kind => kind.Key, key => CreditBookingKind.Get(key));
        builder
            .Property(booking => booking.Cause)
            .HasColumnName("cause")
            // EF never calls a converter for NULL
            .HasConversion(cause => cause!.Key, key => CreditExpiryCause.Get(key));
        builder
            .Property(booking => booking.ActionKind)
            .HasColumnName("action_kind")
            .HasConversion(actionKind => actionKind!.Key, key => CreditActionKind.Get(key));
        builder.Property(booking => booking.OrderingAccountId).HasColumnName("ordering_account_id");
        builder.Property(booking => booking.Amount).HasColumnName("amount");
        builder.Property(booking => booking.BookedAt).HasColumnName("booked_at");

        builder
            .HasOne<CreditBalance>()
            .WithMany()
            .HasForeignKey(booking => booking.AccountId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_bookings_balances_account_id");
        builder
            .HasOne<CreditBalance>()
            .WithMany()
            .HasForeignKey(booking => booking.OrderingAccountId)
            .OnDelete(DeleteBehavior.SetNull)
            .HasConstraintName("fk_bookings_balances_ordering_account_id");
    }
}
