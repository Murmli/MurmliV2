using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Murmli.Backend.Data.Billing;

internal sealed class CreditBookingLotConfiguration : IEntityTypeConfiguration<CreditBookingLot>
{
    public void Configure(EntityTypeBuilder<CreditBookingLot> builder)
    {
        builder.ToTable("booking_lots", BillingSchema.Name);
        builder.HasKey(bookingLot => new { bookingLot.BookingId, bookingLot.LotId }).HasName("pk_booking_lots");
        builder.HasIndex(bookingLot => bookingLot.LotId).HasDatabaseName("ix_booking_lots_lot_id");

        builder.Property(bookingLot => bookingLot.BookingId).HasColumnName("booking_id");
        builder.Property(bookingLot => bookingLot.LotId).HasColumnName("lot_id");
        builder.Property(bookingLot => bookingLot.Amount).HasColumnName("amount");

        builder
            .HasOne<CreditBooking>()
            .WithMany()
            .HasForeignKey(bookingLot => bookingLot.BookingId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_booking_lots_bookings_booking_id");
        builder
            .HasOne<CreditLot>()
            .WithMany()
            .HasForeignKey(bookingLot => bookingLot.LotId)
            .OnDelete(DeleteBehavior.Cascade)
            .HasConstraintName("fk_booking_lots_lots_lot_id");
    }
}
